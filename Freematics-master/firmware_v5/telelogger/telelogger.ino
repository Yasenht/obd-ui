/******************************************************************************
* Arduino sketch of a vehicle data data logger and telemeter for Freematics Hub
* Works with Freematics ONE+ Model A and Model B
* Developed by Stanley Huang <stanley@freematics.com.au>
* Distributed under BSD license
* Visit https://freematics.com/products for hardware information
* Visit https://hub.freematics.com to view live and history telemetry data
*
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
* IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
* AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
* LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
* OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
* THE SOFTWARE.
******************************************************************************/

#include <FreematicsPlus.h>
// protocol table and detection helpers of COBD::detectProtocol() (5.2.0)
#include <utility/obd_detect.h>
#include <httpd.h>
#include "config.h"
#include "telestore.h"
#include "teleclient.h"
#if BOARD_HAS_PSRAM
#include "esp32/himem.h"
#endif
#include "driver/adc.h"
#include "driver/gpio.h"
#include "esp_sleep.h"
#include "esp_task_wdt.h"
#include "nvs_flash.h"
#include "nvs.h"
#if ENABLE_OLED
#include "FreematicsOLED.h"
#endif

/*******************************************************************************
  Firmware identity / BLE application protocol version
  - FIRMWARE_VERSION: bumped for every change made on top of upstream
    telelogger (see FIRMWARE_MODIFICATIONS.md in the app repository).
  - BLE_PROTOCOL_VERSION: 1 = original ASCII command set (upstream + DTC patch),
    2 = adds VER?/CAP?/STAT?, #tag: request matching, read-only OBD/OBDH/UDS
    passthrough, PROTO?, MTU-aware chunked responses. All v1 commands keep
    their v1 behaviour (see BLUETOOTH_PROTOCOL_SPECIFICATION.md).
    5.2.0 keeps protocol version 2 and only adds commands and fields:
    DET?, PROTOS?, DETLOG?, DETECT, OBDRESET, PROTO=, PROTOCLR, PHINT= (vehicle
    protocol detection, see PROTOCOL_DETECTION_ANALYSIS.md), advertised in
    CAP? CMDS; STAT? gains DET/PROTO, PROTO? gains SEL/CACHED/BUS/BITS.
    5.2.1 changes no command: a failed K-Line init reply split over several
    lines ("BUS\rINIT:\r...ERROR", seen on a Golf Mk4) is now recognised as
    BUS_INIT, so the K-Line compatibility pass (ATKW0, ATST FF) runs.
    5.3.0 only adds commands: MON?, MON=0, MON+, MONV?, MONSCAN=, MONP=,
    MONRAW? (receive-only body signals: doors, lights), advertised as MON? in
    CAP? CMDS. Without them the behaviour is that of 5.2.1.
    5.3.1 changes no command: an engine running at 400 rpm or more keeps the
    device out of standby while the car is parked (see obdShowsActivity()).
    5.4.0 keeps protocol version 2: a hung main loop restarts the device, standby
    uses less power, and a low car battery puts the device into deep sleep
    (see "Watchdog and standby power"). STAT? gains RST (last reset reason).
    DTCCLR now clears at once and reports the car's answer (see bleClearDtc()),
    WPWD? no longer returns the password, and nothing is sent to a server
    unless the firmware is built with ENABLE_TELEMETRY 1.
*******************************************************************************/
#define FIRMWARE_NAME "telelogger"
#define FIRMWARE_VERSION "5.4.0"
#define BLE_PROTOCOL_VERSION 2

// states
#define STATE_STORAGE_READY 0x1
#define STATE_OBD_READY 0x2
#define STATE_GPS_READY 0x4
#define STATE_MEMS_READY 0x8
#define STATE_NET_READY 0x10
#define STATE_GPS_ONLINE 0x20
#define STATE_CELL_CONNECTED 0x40
#define STATE_WIFI_CONNECTED 0x80
#define STATE_WORKING 0x100
#define STATE_STANDBY 0x200

typedef struct {
  byte pid;
  byte tier;
  int value;
  uint32_t ts;
} PID_POLLING_INFO;

PID_POLLING_INFO obdData[]= {
  {PID_SPEED, 1},
  {PID_RPM, 1},
  {PID_THROTTLE, 1},
  {PID_ENGINE_LOAD, 1},
  {PID_FUEL_PRESSURE, 2},
  {PID_TIMING_ADVANCE, 2},
  {PID_COOLANT_TEMP, 3},
  {PID_INTAKE_TEMP, 3},
};

CBufferManager bufman;
Task subtask;

#if ENABLE_MEMS
float accBias[3] = {0}; // calibrated reference accelerometer data
float accSum[3] = {0};
float acc[3] = {0};
float gyr[3] = {0};
float mag[3] = {0};
uint8_t accCount = 0;
#endif
int deviceTemp = 0;

// config data
char apn[32];
#if ENABLE_WIFI
char wifiSSID[32] = WIFI_SSID;
char wifiPassword[32] = WIFI_PASSWORD;
#endif
nvs_handle_t nvs;

// live data
String netop;
String ip;
int16_t rssi = 0;
int16_t rssiLast = 0;
char vin[18] = {0};
uint16_t dtc[6] = {0};
// طلبات DTC المؤجلة: تُطلب من processBLE() وتُنفذ في process()
// (لا يجوز إجراء قراءة ECU داخل processBLE() لأنه قد يُستدعى من
//  idleTasks() أثناء معاملة OBD جارية، مما يفسد بيانات UART).
volatile bool dtcRefreshRequested = false;  // قراءة حية للأكواد من ECU
float batteryVoltage = 0;
GPS_DATA* gd = 0;

char devid[12] = {0};
char isoTime[32] = {0};

// stats data
uint32_t lastMotionTime = 0;
uint32_t timeoutsOBD = 0;
uint32_t timeoutsNet = 0;
uint32_t lastStatsTime = 0;

int32_t syncInterval = SERVER_SYNC_INTERVAL * 1000;
int32_t dataInterval = 1000;

#if STORAGE != STORAGE_NONE
int fileid = 0;
uint16_t lastSizeKB = 0;
#endif

byte ledMode = 0;

bool serverSetup(IPAddress& ip);
void serverProcess(int timeout);
void processMEMS(CBuffer* buffer);
bool processGPS(CBuffer* buffer);
// obdSafe=false when called from OBD::idleTasks(), i.e. while an OBD
// transaction with the co-processor is in flight. Commands that need the
// OBD link are then deferred instead of being nested into that transaction.
void processBLE(int timeout, bool obdSafe = true);
// receive-only body signals (5.3.0); declared here because the Arduino builder
// puts the prototypes of all functions before the first one
struct MON_ENTRY;
struct STANDBY_POWER;

class State {
public:
  bool check(uint16_t flags) { return (m_state & flags) == flags; }
  void set(uint16_t flags) { m_state |= flags; }
  void clear(uint16_t flags) { m_state &= ~flags; }
  uint16_t m_state = 0;
};

FreematicsESP32 sys;

class OBD : public COBD
{
protected:
  void idleTasks()
  {
    // do some quick tasks while waiting for OBD response
#if ENABLE_MEMS
    // 5.2.0: protocol detection calls this every ~20 ms for several seconds;
    // stop accumulating before the 8-bit sample counter would wrap
    if (accCount < 250) processMEMS(0);
#endif
    // an OBD request is in flight: never start another one from here
    processBLE(0, false);
  }
};

OBD obd;

MEMS_I2C* mems = 0;

#if STORAGE == STORAGE_SPIFFS
SPIFFSLogger logger;
#elif STORAGE == STORAGE_SD
SDLogger logger;
#endif

#if SERVER_PROTOCOL == PROTOCOL_UDP
TeleClientUDP teleClient;
#else
TeleClientHTTP teleClient;
#endif

#if ENABLE_OLED
OLED_SH1106 oled;
#endif

State state;

/*******************************************************************************
  Vehicle protocol detection (5.2.0)
  Scheduling, persistence, progress reporting and the detection log around
  COBD::detectProtocol() (FreematicsPlus). Replaces the single obd.init()
  calls of 5.1.0 in initialize()/process(); see FIRMWARE_MODIFICATIONS.md and
  PROTOCOL_DETECTION_ANALYSIS.md §9-§10.
  - BOOT round: last working protocol (or manual selection), else the
    co-processor's automatic search.
  - Following rounds while no ECU answers: SHORT (same single attempt) every
    DET_RETRY_INTERVAL, FULL (automatic search + every supported protocol with
    its own init timing) at the first retry and then with an increasing
    back-off, so the ECU is not flooded with initialisation requests.
  - A rise of the battery voltage to charging level (engine started) triggers
    a round immediately.
  - Read errors on a working session: RECOVER (same protocol), then the 5.1.0
    automatic re-initialisation, then "ECU OFF" (standby) as before.
  Diagnostic communication stays read-only: only adapter AT commands and the
  OBD-II request 0100 (010D for KW1281) are sent during detection.
*******************************************************************************/
// host-test-extract: engine begin (firmware_tests/run_tests.sh compiles this part on the host)
#if ENABLE_OBD
#define DET_LOG_SIZE 24                 /* detection log ring buffer entries */
#define DET_RETRY_INTERVAL 5000         /* ms between automatic rounds while no ECU answers */
#define DET_FULL_BACKOFF_MIN 30000      /* ms; doubled after each failed full round: 60, 120, 240, 300 s */
#define DET_FULL_BACKOFF_MAX 300000     /* ms, longest wait between full rounds */
#define DET_CHARGING_VOLTAGE 13.2f      /* V, alternator charging: engine running */
#define DET_VOLTAGE_RISE 0.8f           /* V, rise since the last round treated as engine start */
#define DET_MAX_CANDIDATES 12

// detection states (DET? "DET=")
enum { DET_IDLE = 0, DET_RUNNING, DET_OK, DET_FAILED, DET_ABORTED };
// what started a round (DET? "MODE=")
enum { DET_MODE_NONE = 0, DET_MODE_BOOT, DET_MODE_SHORT, DET_MODE_FULL, DET_MODE_MANUAL,
       DET_MODE_RECOVER, DET_MODE_USER, DET_MODE_USER_FULL, DET_MODE_IGNITION };
static const char* const DET_STATE_NAMES[] = {"IDLE", "RUNNING", "OK", "FAILED", "ABORTED"};
static const char* const DET_MODE_NAMES[] = {"-", "BOOT", "SHORT", "FULL", "MANUAL", "RECOVER",
                                             "USER", "USER_FULL", "IGNITION"};

typedef struct {
  uint32_t seq;          // sequence number (monotonic since boot)
  uint32_t t;            // millis() when the attempt / round started
  uint32_t durationMs;   // attempt / round duration
  uint16_t round;        // detection round number
  uint16_t responseMs;   // first ECU answer after the probe request (0 = none)
  char kind;             // 'A' = one initialisation attempt, 'E' = end of round
  uint8_t proto;         // protocol tried / detected (0xFF = none)
  uint8_t pass;          // OBD_PASS_* (attempt) or DET_MODE_* (end of round)
  uint8_t result;        // OBD_INIT_RESULT
  uint8_t count;         // probe requests sent (attempt) / attempts made (round)
  uint8_t extra;         // adapter commands accepted (bits 0-3) / rejected (bits 4-7)
  uint8_t query;         // PID of the validation request (mode 01)
  uint8_t voltage;       // battery voltage x10 at the end of a round
  char reply[32];        // co-processor reply excerpt (no ',', ';', '=')
} DET_LOG_ENTRY;

typedef struct {
  uint8_t state;         // DET_*
  uint8_t mode;          // DET_MODE_* of the current / last round
  uint16_t round;        // rounds since boot
  uint8_t index;         // attempt index in the current round (0-based)
  uint8_t count;         // attempts planned for the current round
  uint8_t attempts;      // attempts finished in the current round
  uint8_t proto;         // protocol being tried
  uint8_t pass;          // OBD_PASS_* of the attempt being made
  uint8_t attemptResult; // result of the last finished attempt
  uint8_t lastResult;    // reason the last round failed (OBD_INIT_OK after success)
  int16_t active;        // protocol of the working session, -1 = none
  bool activeAuto;       // found by the co-processor's automatic search
  uint8_t bits;          // CAN identifier length of the session (11/29), 0 = unknown/K-Line
  uint8_t selected;      // manual selection (PROTO=, persisted), PROTO_AUTO = automatic
  uint8_t cached;        // last protocol that worked (persisted)
  uint8_t hint;          // protocol suggested by the app for this vehicle (PHINT=, RAM only)
  uint16_t failedRounds; // consecutive failed rounds
  uint32_t roundStart;
  uint32_t attemptStart;
  uint32_t lastRoundEnd;
  uint32_t lastDuration;
  uint32_t lastFullEnd;  // 0 = no full round yet
  uint32_t fullBackoff;
  float lastVoltage;     // battery voltage measured at the end of the last round
  char desc[40];         // ATDP description of the session protocol
} DET_STATUS;

static DET_LOG_ENTRY detLog[DET_LOG_SIZE];
static uint32_t detLogSeq = 0;
static DET_STATUS det = {DET_IDLE, DET_MODE_NONE, 0, 0, 0, 0, 0, 0, OBD_INIT_OK, OBD_INIT_OK,
                         -1, false, 0, PROTO_AUTO, PROTO_AUTO, PROTO_AUTO, 0, 0, 0, 0, 0, 0,
                         DET_FULL_BACKOFF_MIN, 0, {0}};
// requests from BLE commands, carried out by process() outside any OBD transaction
static volatile uint8_t detRequestMode = DET_MODE_NONE; // round to start next
static volatile bool detAbortRequested = false;          // stop the running round
static volatile bool obdResetRequested = false;          // close the session, detect again

// protocol id as sent with ATSP (hex), "-" for none
static int detProtoText(int proto, char* out, int outSize)
{
  if (proto < 0 || proto == 0xFF) return snprintf(out, outSize, "-");
  return snprintf(out, outSize, "%X", proto);
}

static float detReadVoltage()
{
  if (sys.devType > 12) return (float)(analogRead(A0) * 45) / 4095;
  return obd.getVoltage();
}

static bool detSaveU8(const char* key, uint8_t value)
{
  return nvs_set_u8(nvs, key, value) == ESP_OK && nvs_commit(nvs) == ESP_OK;
}

static bool detEraseKey(const char* key)
{
  esp_err_t err = nvs_erase_key(nvs, key);
  if (err != ESP_OK && err != ESP_ERR_NVS_NOT_FOUND) return false;
  return nvs_commit(nvs) == ESP_OK;
}

// protocol a value may be used for: manual selection or automatic cache
static bool detProtocolAllowed(uint8_t proto, bool manual)
{
  const OBD_PROTOCOL_INFO* info = obdProtocolInfo(proto);
  if (!info) return false;
  if (manual) return (info->flags & OBD_PF_MANUAL) != 0;
  return (info->flags & OBD_PF_AUTO_CANDIDATE) && !(info->flags & OBD_PF_EXPERIMENTAL);
}

void detLoadConfig()
{
  uint8_t v;
  if (nvs_get_u8(nvs, "OBD_PSEL", &v) == ESP_OK && detProtocolAllowed(v, true)) det.selected = v;
  if (nvs_get_u8(nvs, "OBD_PLAST", &v) == ESP_OK && detProtocolAllowed(v, false)) det.cached = v;
  Serial.print("[DET] selection:");
  Serial.print(det.selected, HEX);
  Serial.print(" last:");
  Serial.println(det.cached, HEX);
}

static DET_LOG_ENTRY* detLogNext(char kind)
{
  DET_LOG_ENTRY* e = &detLog[detLogSeq % DET_LOG_SIZE];
  memset(e, 0, sizeof(*e));
  e->seq = detLogSeq++;
  e->round = det.round;
  e->kind = kind;
  e->proto = 0xFF;
  return e;
}

static bool detCallback(void* ctx, uint8_t event, uint8_t index,
  const OBD_DETECT_CANDIDATE* c, const OBD_INIT_REPORT* r)
{
  const OBD_PROTOCOL_INFO* info = obdProtocolInfo(c->proto);
  if (event == OBD_DETECT_EV_START) {
    det.index = index;
    det.proto = c->proto;
    det.pass = c->pass;
    det.attemptStart = millis();
    Serial.printf("[DET] round %u step %u/%u: %s (%s)\n", det.round, index + 1, det.count,
      info ? info->code : "?", obdPassName(c->pass));
  } else if (event == OBD_DETECT_EV_END && r) {
    det.attempts++;
    det.attemptResult = r->result;
    DET_LOG_ENTRY* e = detLogNext('A');
    e->t = det.attemptStart;
    e->durationMs = r->durationMs;
    e->responseMs = r->responseMs;
    e->proto = c->proto;
    e->pass = c->pass;
    e->result = r->result;
    e->count = r->probes;
    e->extra = (r->extraAccepted & 0xF) | ((r->extraRejected & 0xF) << 4);
    e->query = (info && (info->flags & OBD_PF_EXPERIMENTAL)) ? PID_SPEED : 0;
    strncpy(e->reply, r->reply, sizeof(e->reply) - 1);
    Serial.printf("[DET] -> %s, %u ms, %u probe(s), reply: %s\n", obdInitResultName(r->result),
      (unsigned int)r->durationMs, r->probes, r->reply[0] ? r->reply : "-");
  }
  // stop when the app changed the selection, reset the session or turned the device off
  return !detAbortRequested && !state.check(STATE_STANDBY);
}

// Protocol id (ATSP numbering) from the ATDP text, e.g. "ISO 15765-4 (CAN
// 11/250)". Used after an automatic search instead of the ATDPN number, whose
// values 8/9 differ between ELM327 (8 = 11/250) and the Freematics enum
// (8 = 29/250). -1 when the text is not recognised.
static int detProtocolFromDescription(const char* d)
{
  int bits = obdCanBitsFromDescription(d);
  if (bits) {
    uint32_t baud = strstr(d, "/250") ? 250000 : strstr(d, "/500") ? 500000 : 0;
    for (unsigned i = 0; i < OBD_PROTOCOL_COUNT; i++) {
      const OBD_PROTOCOL_INFO* info = &OBD_PROTOCOL_TABLE[i];
      if (info->bus == OBD_BUS_CAN && info->bits == bits && info->baud == baud) return info->id;
    }
    return -1;
  }
  if (strstr(d, "9141")) return PROTO_ISO_9141_2;
  if (strstr(d, "14230")) {
    if (strstr(d, "FAST")) return PROTO_KWP2000_FAST;
    if (strstr(d, "5BAUD") || strstr(d, "5 BAUD")) return PROTO_KWP2000_5KBPS;
  }
  return -1;
}

static void detConnected(int proto, uint8_t pass)
{
  bool autoSearch = false;
  det.desc[0] = 0;
  int dpn = obd.getProtocol(det.desc, sizeof(det.desc), &autoSearch);
  if (pass == OBD_PASS_AUTO || pass == OBD_PASS_RECOVER || proto <= 0) {
    // found by the co-processor's search: the protocol was not chosen by us
    int fromText = detProtocolFromDescription(det.desc);
    if (fromText > 0) proto = fromText;
    else if (proto <= 0 && dpn > 0) proto = dpn;
  }
  det.active = proto;
  det.activeAuto = pass == OBD_PASS_AUTO || autoSearch;
  det.bits = obdCanBitsFromDescription(det.desc);
  if (!det.bits) {
    const OBD_PROTOCOL_INFO* info = obdProtocolInfo(proto);
    if (info) det.bits = info->bits;
  }
  det.state = DET_OK;
  det.lastResult = OBD_INIT_OK;
  det.failedRounds = 0;
  det.fullBackoff = DET_FULL_BACKOFF_MIN;
  // remember the protocol for the next connection (never an experimental one)
  if (proto != PROTO_AUTO && proto != det.cached && detProtocolAllowed(proto, false)) {
    det.cached = proto;
    if (!detSaveU8("OBD_PLAST", proto)) Serial.println("[DET] NVS save failed");
  }
}

// Runs one detection round; returns the detected protocol (>= 0) or -1.
int detRun(uint8_t mode)
{
  OBD_DETECT_CANDIDATE list[DET_MAX_CANDIDATES];
  int n;
  if (mode == DET_MODE_RECOVER) {
    // the protocol that was working (or only the manual selection), then the
    // automatic search like 5.1.0 - but with "ATSP 0" first: an explicit
    // ATSP from an earlier round may still be stored in the co-processor
    // (ELM327 keeps it across ATZ), which the 5.1.0 obd.init() never resets
    n = 0;
    if (det.selected != PROTO_AUTO) {
      list[n].proto = det.selected;
      list[n++].pass = OBD_PASS_RECOVER;
    } else {
      if (det.active > 0) {
        list[n].proto = (uint8_t)det.active;
        list[n++].pass = OBD_PASS_RECOVER;
      }
      list[n].proto = PROTO_AUTO;
      list[n++].pass = OBD_PASS_AUTO;
    }
  } else {
    bool full = mode == DET_MODE_FULL || mode == DET_MODE_USER_FULL ||
      (mode == DET_MODE_IGNITION && det.cached == PROTO_AUTO && det.hint == PROTO_AUTO);
    uint8_t preferred = det.hint != PROTO_AUTO ? det.hint : det.cached;
    n = obdBuildCandidates(det.selected, preferred, full, list, DET_MAX_CANDIDATES);
  }
  if (n <= 0) return -1;
  // the K-Line compatibility pass (ATKW0, longer timeout) costs ~15-25 s:
  // only in full rounds and in rounds the user started
  obd.detectKlineCompat = mode == DET_MODE_FULL || mode == DET_MODE_USER_FULL || mode == DET_MODE_USER;
  detAbortRequested = false;
  det.state = DET_RUNNING;
  det.mode = mode;
  det.round++;
  det.count = n;
  det.index = 0;
  det.attempts = 0;
  det.proto = list[0].proto;
  det.pass = list[0].pass;
  det.roundStart = millis();
  Serial.printf("[DET] round %u (%s), %d candidate(s), selection %X\n", det.round,
    DET_MODE_NAMES[mode], n, det.selected);

  uint8_t err = OBD_INIT_OK;
  int proto = obd.detectProtocol(list, n, det.selected, detCallback, 0, &err);
  bool aborted = proto < 0 && (detAbortRequested || state.check(STATE_STANDBY));

  uint32_t now = millis();
  det.lastDuration = now - det.roundStart;
  det.lastRoundEnd = now;
  if (mode == DET_MODE_FULL || mode == DET_MODE_USER_FULL ||
      (mode == DET_MODE_IGNITION && n > 1)) {
    det.lastFullEnd = now ? now : 1;
  }
  if (proto >= 0) {
    detConnected(proto, det.pass);
  } else {
    det.active = -1;
    det.desc[0] = 0;
    det.bits = 0;
    det.lastResult = err;
    det.state = aborted ? DET_ABORTED : DET_FAILED;
    if (!aborted) {
      det.failedRounds++;
      if (mode == DET_MODE_FULL && det.fullBackoff < DET_FULL_BACKOFF_MAX) {
        det.fullBackoff = det.fullBackoff * 2 > DET_FULL_BACKOFF_MAX ? DET_FULL_BACKOFF_MAX : det.fullBackoff * 2;
      }
    }
  }
  det.lastVoltage = detReadVoltage();

  DET_LOG_ENTRY* e = detLogNext('E');
  e->t = det.roundStart;
  e->durationMs = det.lastDuration;
  e->proto = proto >= 0 ? (uint8_t)det.active : 0xFF;
  e->pass = mode;
  e->result = proto >= 0 ? OBD_INIT_OK : err;
  e->count = det.attempts;
  e->voltage = det.lastVoltage > 25.5f ? 255 : (uint8_t)(det.lastVoltage * 10 + 0.5f);
  if (proto >= 0) obdExcerpt(det.desc, e->reply, sizeof(e->reply));
  else if (aborted) strcpy(e->reply, "ABORTED");
  Serial.printf("[DET] round %u %s: %s in %u ms (%u attempt(s))\n", det.round,
    DET_STATE_NAMES[det.state], proto >= 0 ? det.desc : obdInitResultName(err),
    (unsigned int)det.lastDuration, det.attempts);
  return proto >= 0 ? det.active : -1;
}

// Next round to run while no ECU session exists (DET_MODE_NONE = not yet).
static uint8_t detDue()
{
  uint8_t requested = detRequestMode;
  if (requested != DET_MODE_NONE) {
    detRequestMode = DET_MODE_NONE;
    return requested;
  }
  uint32_t now = millis();
  // engine started (alternator charging) since the last failed round: try at once
  if (det.lastVoltage > 0 && batteryVoltage >= DET_CHARGING_VOLTAGE &&
      batteryVoltage - det.lastVoltage >= DET_VOLTAGE_RISE) {
    return DET_MODE_IGNITION;
  }
  if (now - det.lastRoundEnd < DET_RETRY_INTERVAL) return DET_MODE_NONE;
  if (det.selected != PROTO_AUTO) return DET_MODE_MANUAL;
  if (!det.lastFullEnd || now - det.lastFullEnd >= det.fullBackoff) return DET_MODE_FULL;
  return DET_MODE_SHORT;
}

// OBDRESET / PROTO= / DETECT FULL while connected: close the protocol and
// start a new round from scratch
static void detResetSession()
{
  Serial.println("[DET] session reset");
  obd.uninit();   // ATPC: close the current protocol in the co-processor
  state.clear(STATE_OBD_READY);
  obd.errors = 0;
  det.active = -1;
  det.desc[0] = 0;
  det.bits = 0;
  det.state = DET_IDLE;
  if (detRequestMode == DET_MODE_NONE) detRequestMode = DET_MODE_USER;
}

// MAX_OBD_ERRORS consecutive read errors on a working session. 5.1.0 called
// obd.init() (automatic search, 1 s probe). 5.2.0 re-initialises the protocol
// that was working with its own timing, then runs the automatic search (see
// detRun). false = the ECU no longer answers (ignition off): "ECU OFF".
static bool detRecoverSession()
{
  Serial.println("[DET] recovering session");
  return detRun(DET_MODE_RECOVER) >= 0;
}

#if ENABLE_BLE
// Called by the OBD link about every 50 ms while it waits for the
// co-processor (up to several seconds per K-Line attempt): keeps BLE commands
// answered. processBLE(0, false) defers anything that needs the OBD link.
static void detLinkIdle()
{
  static bool busy = false;
  if (busy) return;
  busy = true;
  processBLE(0, false);
  busy = false;
}
#endif
#endif
// host-test-extract: engine end

/*******************************************************************************
  Receive-only body signals (5.3.0)
  Listens to the frames the car already broadcasts on its CAN bus (doors,
  lights...) in short windows between OBD cycles. Nothing is transmitted to the
  vehicle here: only the adapter commands ATH1/ATM1/ATM0/ATH0 are used.
  The firmware does not know what a bit means; the app does, per vehicle.
  See FIRMWARE_MODIFICATIONS.md §55 and BLUETOOTH_PROTOCOL_SPECIFICATION.md §8.8.
*******************************************************************************/
// host-test-extract: monitor begin
#if ENABLE_OBD
#define MON_MAX_WATCH 6           /* CAN IDs the app can watch at once */
#define MON_SCAN_MAX 128          /* distinct CAN IDs kept by one scan */
#define MON_WINDOW 400            /* ms of listening per window */
#define MON_PERIOD 1500           /* ms between the starts of two windows */
#define MON_QUIET_PERIOD 10000    /* ms between windows once the bus proved silent */
#define MON_QUIET_LIMIT 5         /* empty windows before that */
#define MON_CLIENT_TIMEOUT 15000  /* ms without a MON command: stop listening */
#define MON_SCAN_MIN 500          /* ms */
#define MON_SCAN_LIMIT 5000       /* ms, longest pause of live data */
#define MON_SPEED_MAX_AGE 15000   /* ms, a speed reading younger than this counts */
#define MON_LINE_SIZE 56
#define MON_RAW_LINES 4

enum { MON_OK = 0, MON_ERR_SILENT, MON_ERR_FORMAT, MON_ERR_LINK, MON_ERR_CONFLICT };
static const char* const MON_ERR_NAMES[] = {"NONE", "SILENT", "FORMAT", "LINK", "CONFLICT"};
// how the co-processor prints the identifier when it is split in bytes
enum { MON_LAYOUT_UNKNOWN = 0, MON_LAYOUT_2BYTES, MON_LAYOUT_4BYTES };

struct MON_ENTRY {
  uint32_t id;
  uint16_t count;   // frames in this window, 0 = not seen
  uint8_t dlc;
  uint8_t all[8];   // AND of the payloads: bit set = always 1
  uint8_t any[8];   // OR of the payloads: bit clear = always 0
};

typedef struct {
  uint8_t count;        // watched IDs
  uint8_t err;
  uint8_t bits;         // identifier length the layout below belongs to
  uint8_t layout;
  uint8_t quiet;        // consecutive windows without a frame
  bool scanned;         // monScan holds a finished scan
  uint16_t windows;
  uint16_t frames;      // last window
  uint16_t bad;         // last window: lines that could not be read
  uint16_t scanCount;
  uint16_t scanFrames;
  uint32_t lastWindow;  // millis() at its end
  uint32_t lastClient;
} MON_STATUS;

static MON_STATUS mon = {};
static MON_ENTRY monWatch[MON_MAX_WATCH] = {};
static MON_ENTRY* monScan = 0;  // allocated by the first scan
static uint16_t monScanMs = 0;  // requested scan, 0 = none
static bool monScanning = false;
static char monRaw[MON_RAW_LINES][MON_LINE_SIZE] = {};

static int monHexValue(const char* s, int len, uint32_t* value)
{
  uint32_t v = 0;
  if (len < 1 || len > 8) return 0;
  for (int i = 0; i < len; i++) {
    char c = toupper((unsigned char)s[i]);
    if (c >= '0' && c <= '9') v = v << 4 | (uint32_t)(c - '0');
    else if (c >= 'A' && c <= 'F') v = v << 4 | (uint32_t)(c - 'A' + 10);
    else return 0;
  }
  *value = v;
  return 1;
}

// Reads one line of the listening mode into an identifier and its payload.
// Returns the payload length or -1. The text form is not documented for this
// co-processor, so every plausible one is accepted ("7E8 03 41", "07 E8 03 41",
// "00 00 07 E8 03 41", "$7E8,03,41", "7E80341") and whatever could be read in
// two ways is rejected: a wrong door state is worse than none.
static int monParseLine(const char* line, uint8_t bits, uint8_t* layout, uint32_t* id, uint8_t* data)
{
  char buf[MON_LINE_SIZE];
  strncpy(buf, line, sizeof(buf) - 1);
  buf[sizeof(buf) - 1] = 0;
  char* mark = strchr(buf, '<');
  if (mark) {
    // "<DATA ERROR" only says the payload is not an OBD message
    if (!strstr(mark, "DATA ERROR")) return -1;
    *mark = 0;
  }
  const uint32_t idMax = bits == 29 ? 0x1FFFFFFFu : 0x7FFu;
  const char* tok[14];
  int len[14];
  int n = 0;
  const char* p = buf;
  while (*p == ' ' || *p == '$') p++;
  while (*p) {
    if (n == 14) return -1;
    tok[n] = p;
    while (*p && *p != ' ' && *p != ',') {
      if (!isxdigit((unsigned char)*p)) return -1;
      p++;
    }
    len[n] = (int)(p - tok[n]);
    if (len[n] == 0) return -1;
    n++;
    while (*p == ' ' || *p == ',') p++;
  }
  if (n == 0) return -1;

  uint32_t v;
  int first;   // token where the payload starts
  if (n == 1) {
    // no separators: an 11-bit identifier makes the length odd
    int idLen = bits == 29 ? 8 : 3;
    int rest = len[0] - idLen;
    if (rest < 2 || rest > 16 || (rest & 1)) return -1;
    if (!monHexValue(tok[0], idLen, id) || *id > idMax) return -1;
    for (int i = 0; i < rest / 2; i++) {
      monHexValue(tok[0] + idLen + i * 2, 2, &v);
      data[i] = (uint8_t)v;
    }
    return rest / 2;
  }
  if (len[0] == 2) {
    uint32_t b[4] = {0};
    for (int i = 0; i < 4 && i < n; i++) if (len[i] != 2 || !monHexValue(tok[i], 2, &b[i])) return -1;
    // only a full frame (8 data bytes) tells the two forms apart
    if (n == 12 && (bits == 29 || (!b[0] && !b[1] && b[2] <= 7))) *layout = MON_LAYOUT_4BYTES;
    else if (n == 10 && bits == 11 && b[0] <= 7 && *layout == MON_LAYOUT_UNKNOWN) *layout = MON_LAYOUT_2BYTES;
    if (*layout == MON_LAYOUT_4BYTES) {
      first = 4;
      *id = b[0] << 24 | b[1] << 16 | b[2] << 8 | b[3];
    } else if (*layout == MON_LAYOUT_2BYTES) {
      first = 2;
      *id = b[0] << 8 | b[1];
    } else {
      return -1;
    }
  } else if (len[0] == 3 || len[0] == 4 || len[0] == 8) {
    if (bits == 29 && len[0] != 8) return -1;
    first = 1;
    monHexValue(tok[0], len[0], id);
  } else {
    return -1;
  }
  int dlc = n - first;
  if (dlc < 1 || dlc > 8 || *id > idMax) return -1;
  for (int i = 0; i < dlc; i++) {
    if (len[first + i] != 2) return -1;
    monHexValue(tok[first + i], 2, &v);
    data[i] = (uint8_t)v;
  }
  return dlc;
}

static void monAccept(MON_ENTRY* e, const uint8_t* data, int dlc)
{
  // a shorter frame than before is a line that lost its end
  if (e->count && dlc < e->dlc) return;
  if (!e->count || dlc > e->dlc) {
    e->count = 0;
    e->dlc = dlc;
    memset(e->all, 0xFF, sizeof(e->all));
    memset(e->any, 0, sizeof(e->any));
  }
  for (int i = 0; i < dlc; i++) {
    e->all[i] &= data[i];
    e->any[i] |= data[i];
  }
  if (e->count < 999) e->count++;
}

// Identifier length of the current session, 0 when it is not CAN
static uint8_t monCanBits()
{
  if (det.bits) return det.bits;
  switch (det.active) {
  case PROTO_ISO15765_11B_500K:
  case PROTO_ISO15765_11B_250K:
    return 11;
  case PROTO_ISO15765_29B_500K:
  case PROTO_ISO15765_29B_250K:
    return 29;
  }
  return 0;
}

// Leaves the listening mode and restores the header setting the OBD polling
// needs. false = the co-processor did not confirm.
static bool monLeave()
{
  char tmp[48];
  for (int attempt = 0; attempt < 3; attempt++) {
    obd.link->send("ATM0\r");
    uint32_t start = millis(), last = start;
    while (millis() - last < 40 && millis() - start < 600) {
      if (obd.link->read() != -1) last = millis();
    }
    obd.link->flushInput();
    int n = obd.link->sendCommand("ATH0\r", tmp, sizeof(tmp), 500);
    if (n > 0 && strstr(tmp, "OK")) return true;
  }
  return false;
}

// Listens for `ms`. With `scan` every identifier is collected, otherwise the
// watched ones.
static bool monListen(uint32_t ms, bool scan)
{
  uint8_t bits = monCanBits();
  if (!obd.link || !bits) return false;
  if (bits != mon.bits) {
    mon.bits = bits;
    mon.layout = MON_LAYOUT_UNKNOWN;
  }
  MON_ENTRY* table = scan ? monScan : monWatch;
  uint16_t used = scan ? 0 : mon.count;
  for (int i = 0; i < mon.count && !scan; i++) monWatch[i].count = 0;
  for (int i = 0; i < MON_RAW_LINES; i++) monRaw[i][0] = 0;

  char line[MON_LINE_SIZE];
  int n = 0, raw = 0;
  bool overrun = false;
  uint32_t frames = 0, bad = 0;
  obd.link->flushInput();
  obd.link->sendCommand("ATH1\r", line, sizeof(line), 1000);
  obd.link->send("ATM1\r");
  uint32_t start = millis(), lastBle = start;
  while (millis() - start < ms && !obdResetRequested) {
    int c = obd.link->read();
    bool end = c == '\r' || c == '\n' || c == '>';
    if (!end && c != -1) {
      if (n < (int)sizeof(line) - 1) line[n++] = (char)c;
      else overrun = true;
      continue;
    }
    if (end && n > 0) {
      line[n] = 0;
      if (raw < MON_RAW_LINES) strcpy(monRaw[raw++], line);
      uint32_t id = 0;
      uint8_t data[8];
      int dlc = overrun ? -1 : monParseLine(line, bits, &mon.layout, &id, data);
      if (dlc > 0) {
        frames++;
        int i = 0;
        while (i < used && table[i].id != id) i++;
        if (i == used && scan && used < MON_SCAN_MAX) {
          memset(&table[used], 0, sizeof(table[0]));
          table[used++].id = id;
        }
        if (i < used) monAccept(&table[i], data, dlc);
      } else if (strcmp(line, "OK") && strncmp(line, "AT", 2)) {
        bad++;
      }
    }
    if (end) {
      n = 0;
      overrun = false;
    }
    // keep BLE answered; a command that needs the OBD link is deferred
    if (n == 0 && millis() - lastBle >= 80) {
      lastBle = millis();
      processBLE(0, false);
    }
  }
  bool left = monLeave();

  mon.frames = frames > 0xFFFF ? 0xFFFF : frames;
  mon.bad = bad > 0xFFFF ? 0xFFFF : bad;
  mon.lastWindow = millis();
  if (scan) {
    mon.scanCount = used;
    mon.scanFrames = mon.frames;
  }
  if (frames) {
    mon.quiet = 0;
    mon.err = MON_OK;
  } else if (bad) {
    mon.err = MON_ERR_FORMAT;
  } else {
    if (mon.quiet < 255) mon.quiet++;
    if (scan || mon.quiet >= MON_QUIET_LIMIT) mon.err = MON_ERR_SILENT;
  }
  if (!left) {
    // the polling cannot read replies in this mode: start a clean session
    Serial.println("[MON] co-processor did not leave the listening mode");
    mon.count = 0;
    mon.err = MON_ERR_LINK;
    obdResetRequested = true;
    return false;
  }
  return true;
}

static bool monActive()
{
  return mon.count && state.check(STATE_OBD_READY) && monCanBits() &&
    millis() - mon.lastClient < MON_CLIENT_TIMEOUT;
}

static bool monMoving()
{
  return obdData[0].ts && millis() - obdData[0].ts < MON_SPEED_MAX_AGE && obdData[0].value > 0;
}

// ms until listening is due, 0xFFFFFFFF when nothing is requested
static uint32_t monWait()
{
  if (monScanMs) return 0;
  if (!monActive()) return 0xFFFFFFFF;
  uint32_t pause = mon.quiet >= MON_QUIET_LIMIT ? MON_QUIET_PERIOD : MON_PERIOD - MON_WINDOW;
  uint32_t past = millis() - mon.lastWindow;
  return !mon.windows || past >= pause ? 0 : pause - past;
}

// Called between OBD cycles only (end of process())
static void monPoll()
{
  if (monWait()) return;
  if (monScanMs) {
    uint32_t ms = monScanMs;
    monScanMs = 0;
    if (!state.check(STATE_OBD_READY) || monMoving()) return;
    if (!monScan) monScan = (MON_ENTRY*)calloc(MON_SCAN_MAX, sizeof(MON_ENTRY));
    if (!monScan) return;
    monScanning = true;
    mon.scanned = monListen(ms, true);
    monScanning = false;
    return;
  }
  if (monListen(MON_WINDOW, false) && ++mon.windows == 0) mon.windows = 1;
}

// OBD errors are about to trigger a recovery. If listening was running it is
// the first suspect: stop it, the existing functions have priority.
static void monOnObdErrors()
{
  if (!mon.count || !mon.windows || millis() - mon.lastWindow > MON_QUIET_PERIOD) return;
  mon.count = 0;
  mon.err = MON_ERR_CONFLICT;
}

static int monFormatEntry(const MON_ENTRY* e, char* out, int outSize)
{
  int n = snprintf(out, outSize, ";%X:%u:%u:", (unsigned int)e->id, (unsigned int)e->dlc, (unsigned int)e->count);
  if (!e->count) return n + snprintf(out + n, outSize - n, "-:-");
  for (int i = 0; i < e->dlc; i++) n += snprintf(out + n, outSize - n, "%02X", e->all[i]);
  n += snprintf(out + n, outSize - n, ":");
  for (int i = 0; i < e->dlc; i++) n += snprintf(out + n, outSize - n, "%02X", e->any[i]);
  return n;
}
#define MON_ENTRY_TEXT 52         /* longest text of one entry */

// MON?, MON=0, MON+<id>, MONV?, MONSCAN=<ms>, MONP=<index>, MONRAW?
// None of them uses the OBD link: they report or queue work for monPoll().
static int monCommand(const char* cmd, char* out, int outSize)
{
  mon.lastClient = millis();
  if (!strcmp(cmd, "MON?")) {
    int n = snprintf(out, outSize, "MON=%u;MAX=%d;BITS=%u;N=%u;FR=%u;BAD=%u;LAY=%u;ERR=%s;SCAN=%s;IDS=",
      mon.count, MON_MAX_WATCH, monCanBits(), mon.windows, mon.frames, mon.bad, mon.layout,
      MON_ERR_NAMES[mon.err], monScanning || monScanMs ? "RUN" : mon.scanned ? "DONE" : "NONE");
    for (int i = 0; i < mon.count; i++) {
      n += snprintf(out + n, outSize - n, i ? ",%X" : "%X", (unsigned int)monWatch[i].id);
    }
    return n;
  }
  if (!strcmp(cmd, "MON=0")) {
    mon.count = 0;
    mon.windows = 0;
    mon.quiet = 0;
    mon.err = MON_OK;
    return snprintf(out, outSize, "OK");
  }
  if (!strcmp(cmd, "MONV?")) {
    int n = snprintf(out, outSize, "N=%u;AGE=%lu;ERR=%s", mon.windows,
      mon.windows ? (unsigned long)(millis() - mon.lastWindow) : 0ul, MON_ERR_NAMES[mon.err]);
    for (int i = 0; i < mon.count && mon.windows; i++) n += monFormatEntry(&monWatch[i], out + n, outSize - n);
    return n;
  }
  if (!strcmp(cmd, "MONRAW?")) {
    int n = snprintf(out, outSize, "RAW=");
    for (int i = 0; i < MON_RAW_LINES && monRaw[i][0]; i++) {
      n += snprintf(out + n, outSize - n, i ? "|%s" : "%s", monRaw[i]);
    }
    return n;
  }
  if (!strncmp(cmd, "MONP=", 5)) {
    if (monScanning || monScanMs) return snprintf(out, outSize, "ERR:BUSY");
    if (!mon.scanned || !monScan) return snprintf(out, outSize, "ERR:NO_SCAN");
    int index = atoi(cmd + 5);
    if (index < 0) return snprintf(out, outSize, "ERR:FORMAT");
    int n = snprintf(out, outSize, "OFF=%d;TOT=%u;FR=%u;BAD=%u;ERR=%s", index, mon.scanCount,
      mon.scanFrames, mon.bad, MON_ERR_NAMES[mon.err]);
    while (index < mon.scanCount && outSize - n > MON_ENTRY_TEXT + 12) {
      n += monFormatEntry(&monScan[index++], out + n, outSize - n);
    }
    return n + snprintf(out + n, outSize - n, ";NEXT=%d", index < mon.scanCount ? index : -1);
  }

  // the rest starts listening
  if (!state.check(STATE_OBD_READY)) return snprintf(out, outSize, "ERR:NO_OBD");
  uint8_t bits = monCanBits();
  if (!bits) return snprintf(out, outSize, "ERR:NOT_CAN");
  if (!strncmp(cmd, "MON+", 4)) {
    uint32_t id = 0;
    if (!monHexValue(cmd + 4, strlen(cmd + 4), &id) || id > (bits == 29 ? 0x1FFFFFFFu : 0x7FFu)) {
      return snprintf(out, outSize, "ERR:FORMAT");
    }
    for (int i = 0; i < mon.count; i++) if (monWatch[i].id == id) return snprintf(out, outSize, "OK");
    if (mon.count >= MON_MAX_WATCH) return snprintf(out, outSize, "ERR:FULL");
    memset(&monWatch[mon.count], 0, sizeof(monWatch[0]));
    monWatch[mon.count++].id = id;
    mon.err = MON_OK;
    mon.quiet = 0;
    return snprintf(out, outSize, "OK");
  }
  if (!strncmp(cmd, "MONSCAN=", 8)) {
    int ms = atoi(cmd + 8);
    if (ms < MON_SCAN_MIN || ms > MON_SCAN_LIMIT) return snprintf(out, outSize, "ERR:FORMAT");
    if (monMoving()) return snprintf(out, outSize, "ERR:MOVING");
    if (monScanning || monScanMs) return snprintf(out, outSize, "ERR:BUSY");
    mon.scanned = false;
    monScanMs = ms;
    return snprintf(out, outSize, "OK");
  }
  return snprintf(out, outSize, "ERROR");
}
#endif
// host-test-extract: monitor end

void printTimeoutStats()
{
  Serial.print("Timeouts: OBD:");
  Serial.print(timeoutsOBD);
  Serial.print(" Network:");
  Serial.println(timeoutsNet);
}

void beep(int duration)
{
    // turn on buzzer at 2000Hz frequency 
    sys.buzzer(2000);
    delay(duration);
    // turn off buzzer
    sys.buzzer(0);
}

#if LOG_EXT_SENSORS
void processExtInputs(CBuffer* buffer)
{
#if LOG_EXT_SENSORS == 1
  uint8_t levels[2] = {(uint8_t)digitalRead(PIN_SENSOR1), (uint8_t)digitalRead(PIN_SENSOR2)};
  buffer->add(PID_EXT_SENSORS, ELEMENT_UINT8, levels, sizeof(levels), 2);
#elif LOG_EXT_SENSORS == 2
  uint16_t reading[] = {adc1_get_raw(ADC1_CHANNEL_0), adc1_get_raw(ADC1_CHANNEL_1)};
  Serial.print("GPIO0:");
  Serial.print((float)reading[0] * 3.15 / 4095 - 0.01);
  Serial.print(" GPIO1:");
  Serial.println((float)reading[1] * 3.15 / 4095 - 0.01);
  buffer->add(PID_EXT_SENSORS, ELEMENT_UINT16, reading, sizeof(reading), 2);
#endif
}
#endif

/*******************************************************************************
  HTTP API
*******************************************************************************/
#if ENABLE_HTTPD
int handlerLiveData(UrlHandlerParam* param)
{
    char *buf = param->pucBuffer;
    int bufsize = param->bufSize;
    int n = snprintf(buf, bufsize, "{\"obd\":{\"vin\":\"%s\",\"battery\":%.1f,\"pid\":[", vin, batteryVoltage);
    uint32_t t = millis();
    for (int i = 0; i < sizeof(obdData) / sizeof(obdData[0]); i++) {
        n += snprintf(buf + n, bufsize - n, "{\"pid\":%u,\"value\":%d,\"age\":%u},",
            0x100 | obdData[i].pid, obdData[i].value, (unsigned int)(t - obdData[i].ts));
    }
    n--;
    n += snprintf(buf + n, bufsize - n, "]}");
#if ENABLE_MEMS
    if (accCount) {
      n += snprintf(buf + n, bufsize - n, ",\"mems\":{\"acc\":[%d,%d,%d],\"stationary\":%u}",
          (int)((accSum[0] / accCount - accBias[0]) * 100), (int)((accSum[1] / accCount - accBias[1]) * 100), (int)((accSum[2] / accCount - accBias[2]) * 100),
          (unsigned int)(millis() - lastMotionTime));
    }
#endif
    if (gd && gd->ts) {
      n += snprintf(buf + n, bufsize - n, ",\"gps\":{\"utc\":\"%s\",\"lat\":%f,\"lng\":%f,\"alt\":%f,\"speed\":%f,\"sat\":%d,\"age\":%u}",
          isoTime, gd->lat, gd->lng, gd->alt, gd->speed, (int)gd->sat, (unsigned int)(millis() - gd->ts));
    }
    buf[n++] = '}';
    param->contentLength = n;
    param->contentType=HTTPFILETYPE_JSON;
    return FLAG_DATA_RAW;
}
#endif

/*******************************************************************************
  Watchdog and standby power (5.4.0)
*******************************************************************************/
// host-test-extract: power begin
/*
  While the car is parked the device keeps BLE on, so the app can connect. That
  costs current all night. Once the car battery stays below
  STANDBY_LOW_VOLTAGE for STANDBY_LOW_TIME, the device goes into deep sleep
  and looks at the voltage once a minute. It starts again when the voltage has
  risen by DEEP_SLEEP_WAKE_RISE (engine started, charger connected).
  The rise is relative because the voltage input is not calibrated.
  A connected phone delays the sleep, but not below STANDBY_CRITICAL_VOLTAGE.
*/
#define STANDBY_LOW_VOLTAGE 12.0f      /* V */
#define STANDBY_CRITICAL_VOLTAGE 11.5f /* V */
#define STANDBY_LOW_TIME 300000        /* ms */
#define DEEP_SLEEP_WAKE_RISE 0.8f      /* V */
#define VOLTAGE_PLAUSIBLE 6.0f         /* V: below this it is USB power or no reading */

struct STANDBY_POWER {
  bool low;
  uint32_t lowSince;
};

bool standbyMustSleep(STANDBY_POWER& p, float v, bool connected, uint32_t now)
{
  bool low = v >= VOLTAGE_PLAUSIBLE && v < STANDBY_LOW_VOLTAGE &&
    (!connected || v < STANDBY_CRITICAL_VOLTAGE);
  if (!low) {
    p.low = false;
    return false;
  }
  if (!p.low) {
    p.low = true;
    p.lowSince = now;
  }
  return now - p.lowSince >= STANDBY_LOW_TIME;
}

bool deepSleepMustContinue(float v, float sleepVoltage)
{
  return v >= VOLTAGE_PLAUSIBLE && v < sleepVoltage + DEEP_SLEEP_WAKE_RISE;
}
// host-test-extract: power end

// Longest time the main loop may go without calling processBLE(). The slowest
// legitimate step (waking the co-processor) takes about 30 s.
#define LOOP_WATCHDOG_TIMEOUT 120      /* s */
#define DEEP_SLEEP_CHECK_INTERVAL 60   /* s */
#define STANDBY_VOLTAGE_INTERVAL 5000  /* ms */
#define STANDBY_ADV_INTERVAL 0x320     /* x 0.625 ms = 500 ms */
#define STANDBY_CPU_MHZ 80             /* lowest clock the radio works with */

// voltage at which deep sleep began; survives deep sleep only
RTC_DATA_ATTR float deepSleepVoltage = 0;

static const gpio_num_t deepSleepPins[] = {
  (gpio_num_t)PIN_LINK_RESET, // high: do not reset (wake) the co-processor
  (gpio_num_t)PIN_LINK_UART_TX, // idle: any byte would wake the co-processor
  (gpio_num_t)PIN_GPS_POWER, // off
  (gpio_num_t)PIN_BEE_PWR, // off
};

// Only for devices whose voltage input is wired to the ESP32 (devType > 12);
// asking the co-processor instead would wake it.
static float readInputVoltage()
{
  uint32_t sum = 0;
  for (byte i = 0; i < 16; i++) sum += analogRead(A0);
  return (float)sum / 16 * 45 / 4095;
}

static void startDeepSleep()
{
  esp_sleep_enable_timer_wakeup((uint64_t)DEEP_SLEEP_CHECK_INTERVAL * 1000000);
  esp_deep_sleep_start();
}

// called first in setup()
static void resumeFromDeepSleep()
{
  if (esp_reset_reason() != ESP_RST_DEEPSLEEP) return;
  // the pins are still held, so sleeping again changes nothing outside
  if (deepSleepMustContinue(readInputVoltage(), deepSleepVoltage)) startDeepSleep();
  for (gpio_num_t pin : deepSleepPins) gpio_hold_dis(pin);
}

// called repeatedly while waiting in standby
static void standbyPowerPoll()
{
  static STANDBY_POWER power = {false, 0};
  static uint32_t lastCheck = 0;
  if (sys.devType <= 12 || millis() - lastCheck < STANDBY_VOLTAGE_INTERVAL) return;
  lastCheck = millis();
  float v = readInputVoltage();
  batteryVoltage = v;
#if ENABLE_BLE
  bool connected = ble_is_connected();
#else
  bool connected = false;
#endif
  if (!standbyMustSleep(power, v, connected, millis())) return;

  Serial.print("[SYS] LOW BATTERY, DEEP SLEEP AT ");
  Serial.println(v);
  Serial.flush();
  deepSleepVoltage = v;
#if ENABLE_BLE
  ble_stop();
#endif
#if ENABLE_MEMS
  if (mems) mems->end();
#endif
  for (gpio_num_t pin : deepSleepPins) gpio_hold_en(pin);
  startDeepSleep();
}

static void startLoopWatchdog()
{
  // watch this task only: the network task may legitimately be busy for long
  disableCore0WDT();
  esp_task_wdt_init(LOOP_WATCHDOG_TIMEOUT, true);
  esp_task_wdt_add(NULL);
}

/*******************************************************************************
  Reading and processing OBD data
*******************************************************************************/
// host-test-extract: activity begin
/*
  5.3.1: what counts as "activity" for the stationary timer (STATIONARY_TIME_TABLE).
  Upstream counted only a speed of 2 km/h or more, so a parked car with its
  engine running (a workshop check, waiting with the A/C on) went into standby
  after 180 s. An engine turning at ENGINE_RUNNING_RPM or more now counts too.
  The RPM reading must be recent: a value older than ENGINE_RPM_MAX_AGE ms
  (reads failing, PID not polled) does not keep the device awake.
  Engine off with the ignition on reports 0 rpm, so the 180 s timer runs as before.
*/
#define ENGINE_RUNNING_RPM 400    /* rpm: below normal idle, above cranking */
#define ENGINE_RPM_MAX_AGE 10000  /* ms */
bool obdShowsActivity(int kph, int rpm, uint32_t rpmTs, uint32_t now)
{
  if (kph >= 2) return true;
  return rpmTs != 0 && rpm >= ENGINE_RUNNING_RPM && now - rpmTs <= ENGINE_RPM_MAX_AGE;
}
// host-test-extract: activity end

#if ENABLE_OBD
// host-test-extract: polling begin
/*
  5.4.0: index of the next supported PID of `tier`, or -1 at the end of the
  tier (then `pos` starts over). Replaces index arithmetic that read past the
  end of obdData[] and wrote before the start of its counters.
*/
int nextPidOfTier(const PID_POLLING_INFO* pids, int count, int tier, int& pos, bool (*supported)(byte))
{
  while (pos < count) {
    int i = pos++;
    if (pids[i].tier == tier && supported(pids[i].pid)) return i;
  }
  pos = 0;
  return -1;
}
// host-test-extract: polling end

static bool obdPidSupported(byte pid) { return obd.isValidPID(pid); }

static bool pollPid(CBuffer* buffer, PID_POLLING_INFO& info)
{
  int value;
  if (!obd.readPID(info.pid, value)) {
    timeoutsOBD++;
    printTimeoutStats();
    return false;
  }
  info.ts = millis();
  info.value = value;
  buffer->add((uint16_t)info.pid | 0x100, ELEMENT_INT32, &value, sizeof(value));
  return true;
}

void processOBD(CBuffer* buffer)
{
  const int count = sizeof(obdData) / sizeof(obdData[0]);
  static int pos2 = 0, pos3 = 0;
  // every PID of tier 1, then one slower PID: tier 2 in turn, and one of
  // tier 3 after each pass through tier 2
  bool ok = true;
  int pos1 = 0;
  for (int i; ok && (i = nextPidOfTier(obdData, count, 1, pos1, obdPidSupported)) >= 0;) {
    ok = pollPid(buffer, obdData[i]);
  }
  if (ok) {
    int i = nextPidOfTier(obdData, count, 2, pos2, obdPidSupported);
    if (i < 0) i = nextPidOfTier(obdData, count, 3, pos3, obdPidSupported);
    if (i >= 0) pollPid(buffer, obdData[i]);
  }
  // obdData[0] = PID_SPEED, obdData[1] = PID_RPM (both tier 1)
  uint32_t now = millis();
  if (obdShowsActivity(obdData[0].value, obdData[1].value, obdData[1].ts, now)) {
    lastMotionTime = now;
  }
}
#endif

bool initGPS()
{
  // start GNSS receiver
  if (sys.gpsBeginExt()) {
    Serial.println("GNSS:OK(E)");
  } else if (sys.gpsBegin()) {
    Serial.println("GNSS:OK(I)");
  } else {
    Serial.println("GNSS:NO");
    return false;
  }
  return true;
}

bool processGPS(CBuffer* buffer)
{
  static uint32_t lastGPStime = 0;
  static float lastGPSLat = 0;
  static float lastGPSLng = 0;

  if (!gd) {
    lastGPStime = 0;
    lastGPSLat = 0;
    lastGPSLng = 0;
  }
#if GNSS == GNSS_STANDALONE
  if (state.check(STATE_GPS_READY)) {
    // read parsed GPS data
    if (!sys.gpsGetData(&gd)) {
      return false;
    }
  }
#else
    if (!teleClient.cell.getLocation(&gd)) {
      return false;
    }
#endif
  if (!gd || lastGPStime == gd->time) return false;
  if (gd->date) {
    // generate ISO time string
    char *p = isoTime + sprintf(isoTime, "%04u-%02u-%02uT%02u:%02u:%02u",
        (unsigned int)(gd->date % 100) + 2000, (unsigned int)(gd->date / 100) % 100, (unsigned int)(gd->date / 10000),
        (unsigned int)(gd->time / 1000000), (unsigned int)(gd->time % 1000000) / 10000, (unsigned int)(gd->time % 10000) / 100);
    unsigned char tenth = (gd->time % 100) / 10;
    if (tenth) p += sprintf(p, ".%c00", '0' + tenth);
    *p = 'Z';
    *(p + 1) = 0;
  }
  if (gd->lng == 0 && gd->lat == 0) {
    // coordinates not ready
    if (gd->date) {
      Serial.print("[GNSS] ");
      Serial.println(isoTime);
    }
    return false;
  }
  if ((lastGPSLat || lastGPSLng) && (abs(gd->lat - lastGPSLat) > 0.001 || abs(gd->lng - lastGPSLng) > 0.001)) {
    // invalid coordinates data
    lastGPSLat = 0;
    lastGPSLng = 0;
    return false;
  }
  lastGPSLat = gd->lat;
  lastGPSLng = gd->lng;

  float kph = gd->speed * 1.852f;
  if (kph >= 2) lastMotionTime = millis();

  if (buffer) {
    buffer->add(PID_GPS_TIME, ELEMENT_UINT32, &gd->time, sizeof(uint32_t));
    buffer->add(PID_GPS_LATITUDE, ELEMENT_FLOAT, &gd->lat, sizeof(float));
    buffer->add(PID_GPS_LONGITUDE, ELEMENT_FLOAT, &gd->lng, sizeof(float));
    buffer->add(PID_GPS_ALTITUDE, ELEMENT_FLOAT_D1, &gd->alt, sizeof(float)); /* m */
    buffer->add(PID_GPS_SPEED, ELEMENT_FLOAT_D1, &kph, sizeof(kph));
    buffer->add(PID_GPS_HEADING, ELEMENT_UINT16, &gd->heading, sizeof(uint16_t));
    if (gd->sat) buffer->add(PID_GPS_SAT_COUNT, ELEMENT_UINT8, &gd->sat, sizeof(uint8_t));
    if (gd->hdop) buffer->add(PID_GPS_HDOP, ELEMENT_UINT8, &gd->hdop, sizeof(uint8_t));
  }
  
  Serial.print("[GNSS] ");
  Serial.print(gd->lat, 6);
  Serial.print(' ');
  Serial.print(gd->lng, 6);
  Serial.print(' ');
  Serial.print((int)kph);
  Serial.print("km/h");
  Serial.print(" SATS:");
  Serial.print(gd->sat);
  Serial.print(" HDOP:");
  Serial.print(gd->hdop);
  Serial.print(" Course:");
  Serial.println(gd->heading);
  //Serial.println(gd->errors);
  lastGPStime = gd->time;
  return true;
}

bool waitMotionGPS(int timeout)
{
  unsigned long t = millis();
  lastMotionTime = 0;
  do {
      serverProcess(100);
    if (!processGPS(0)) continue;
    if (lastMotionTime) return true;
  } while (millis() - t < timeout);
  return false;
}

#if ENABLE_MEMS
void processMEMS(CBuffer* buffer)
{
  if (!state.check(STATE_MEMS_READY)) return;

  // load and store accelerometer data
  float temp;
#if ENABLE_ORIENTATION
  ORIENTATION ori;
  if (!mems->read(acc, gyr, mag, &temp, &ori)) return;
#else
  if (!mems->read(acc, gyr, mag, &temp)) return;
#endif
  deviceTemp = (int)temp;

  accSum[0] += acc[0];
  accSum[1] += acc[1];
  accSum[2] += acc[2];
  accCount++;

  if (buffer) {
    if (accCount) {
      float value[3];
      value[0] = accSum[0] / accCount - accBias[0];
      value[1] = accSum[1] / accCount - accBias[1];
      value[2] = accSum[2] / accCount - accBias[2];
      buffer->add(PID_ACC, ELEMENT_FLOAT_D2, value, sizeof(value), 3);
/*
      Serial.print("[ACC] ");
      Serial.print(value[0]);
      Serial.print('/');
      Serial.print(value[1]);
      Serial.print('/');
      Serial.println(value[2]);
*/
#if ENABLE_ORIENTATION
      value[0] = ori.yaw;
      value[1] = ori.pitch;
      value[2] = ori.roll;
      buffer->add(PID_ORIENTATION, ELEMENT_FLOAT_D2, value, sizeof(value), 3);
#endif
#if 0
      // calculate motion
      float motion = 0;
      for (byte i = 0; i < 3; i++) {
        motion += value[i] * value[i];
      }
      if (motion >= MOTION_THRESHOLD * MOTION_THRESHOLD) {
        lastMotionTime = millis();
        Serial.print("Motion:");
        Serial.println(motion);
      }
#endif
    }
    accSum[0] = 0;
    accSum[1] = 0;
    accSum[2] = 0;
    accCount = 0;
  }
}

void calibrateMEMS()
{
  if (state.check(STATE_MEMS_READY)) {
    accBias[0] = 0;
    accBias[1] = 0;
    accBias[2] = 0;
    int n;
    unsigned long t = millis();
    for (n = 0; millis() - t < 1000; n++) {
      float acc[3];
      if (!mems->read(acc)) continue;
      accBias[0] += acc[0];
      accBias[1] += acc[1];
      accBias[2] += acc[2];
      delay(10);
    }
    accBias[0] /= n;
    accBias[1] /= n;
    accBias[2] /= n;
    Serial.print("ACC BIAS:");
    Serial.print(accBias[0]);
    Serial.print('/');
    Serial.print(accBias[1]);
    Serial.print('/');
    Serial.println(accBias[2]);
  }
}
#endif

void printTime()
{
  time_t utc;
  time(&utc);
  struct tm *btm = gmtime(&utc);
  if (btm->tm_year > 100) {
    // valid system time available
    char buf[64];
    sprintf(buf, "%04u-%02u-%02u %02u:%02u:%02u",
      1900 + btm->tm_year, btm->tm_mon + 1, btm->tm_mday, btm->tm_hour, btm->tm_min, btm->tm_sec);
    Serial.print("UTC:");
    Serial.println(buf);
  }
}

/*******************************************************************************
  Initializing all data logging components
*******************************************************************************/
void initialize()
{
  // dump buffer data
  bufman.purge();

#if ENABLE_MEMS
  if (state.check(STATE_MEMS_READY)) {
    calibrateMEMS();
  }
#endif

#if GNSS == GNSS_STANDALONE
  if (!state.check(STATE_GPS_READY)) {
    if (initGPS()) {
      state.set(STATE_GPS_READY);
    }
  }
#endif

#if ENABLE_OBD
  // initialize OBD communication
  if (!state.check(STATE_OBD_READY)) {
    timeoutsOBD = 0;
    // 5.2.0: detection round (last working protocol / manual selection,
    // else automatic search) instead of a single obd.init()
    if (detRun(DET_MODE_BOOT) >= 0) {
      Serial.println("OBD:OK");
      state.set(STATE_OBD_READY);
#if ENABLE_OLED
      oled.println("OBD OK");
#endif
    } else {
      Serial.println("OBD:NO");
      //state.clear(STATE_WORKING);
      //return;
    }
  }
#endif

#if STORAGE != STORAGE_NONE
  if (!state.check(STATE_STORAGE_READY)) {
    // init storage
    if (logger.init()) {
      state.set(STATE_STORAGE_READY);
    }
  }
  if (state.check(STATE_STORAGE_READY)) {
    fileid = logger.begin();
  }
#endif

  // re-try OBD if connection not established
#if ENABLE_OBD
  if (state.check(STATE_OBD_READY)) {
    char buf[128];
    if (obd.getVIN(buf, sizeof(buf))) {
      memcpy(vin, buf, sizeof(vin) - 1);
      Serial.print("VIN:");
      Serial.println(vin);
    }
    int dtcCount = obd.readDTC(dtc, sizeof(dtc) / sizeof(dtc[0]));
    if (dtcCount > 0) {
      Serial.print("DTC:");
      Serial.println(dtcCount);
    }
#if ENABLE_OLED
    oled.print("VIN:");
    oled.println(vin);
#endif
  }
#endif

  // check system time
  printTime();

  lastMotionTime = millis();
  state.set(STATE_WORKING);

#if ENABLE_OLED
  delay(1000);
  oled.clear();
  oled.print("DEVICE ID: ");
  oled.println(devid);
  oled.setCursor(0, 7);
  oled.print("Packets");
  oled.setCursor(80, 7);
  oled.print("KB Sent");
  oled.setFontSize(FONT_SIZE_MEDIUM);
#endif
}

void showStats()
{
  uint32_t t = millis() - teleClient.startTime;
  char buf[32];
  sprintf(buf, "%02u:%02u.%c ", t / 60000, (t % 60000) / 1000, (t % 1000) / 100 + '0');
  Serial.print("[NET] ");
  Serial.print(buf);
  Serial.print("| Packet #");
  Serial.print(teleClient.txCount);
  Serial.print(" | Out: ");
  Serial.print(teleClient.txBytes >> 10);
  Serial.print(" KB | In: ");
  Serial.print(teleClient.rxBytes);
  Serial.print(" bytes | ");
  Serial.print((unsigned int)((uint64_t)(teleClient.txBytes + teleClient.rxBytes) * 3600 / (millis() - teleClient.startTime)));
  Serial.print(" KB/h");

  Serial.println();
#if ENABLE_OLED
  oled.setCursor(0, 2);
  oled.println(timestr);
  oled.setCursor(0, 5);
  oled.printInt(teleClient.txCount, 2);
  oled.setCursor(80, 5);
  oled.printInt(teleClient.txBytes >> 10, 3);
#endif
}

bool waitMotion(long timeout)
{
#if ENABLE_MEMS
  unsigned long t = millis();
  if (state.check(STATE_MEMS_READY)) {
    do {
      // calculate relative movement
      float motion = 0;
      float acc[3];
      if (!mems->read(acc)) continue;
      if (accCount == 10) {
        accCount = 0;
        accSum[0] = 0;
        accSum[1] = 0;
        accSum[2] = 0;
      }
      accSum[0] += acc[0];
      accSum[1] += acc[1];
      accSum[2] += acc[2];
      accCount++;
      for (byte i = 0; i < 3; i++) {
        float m = (acc[i] - accBias[i]);
        motion += m * m;
      }
#if ENABLE_HTTPD
      serverProcess(100);
#endif
      processBLE(100);
      standbyPowerPoll();
      // check movement
      if (motion >= MOTION_THRESHOLD * MOTION_THRESHOLD) {
        //lastMotionTime = millis();
        Serial.println(motion);
        return true;
      }
    } while (state.check(STATE_STANDBY) && ((long)(millis() - t) < timeout || timeout == -1));
    return false;
  }
#endif
  // No motion sensor (5.4.0; was one endless delay without BLE): wake up when
  // the engine is charging the battery, or on the ON command.
  uint32_t start = millis();
  while (state.check(STATE_STANDBY) && (timeout == -1 || millis() - start < (uint32_t)timeout)) {
#if ENABLE_HTTPD
    serverProcess(100);
#endif
    processBLE(100);
    standbyPowerPoll();
    if (sys.devType > 12 && readInputVoltage() >= JUMPSTART_VOLTAGE) return true;
  }
  return false;
}

/*******************************************************************************
  Collecting and processing data
*******************************************************************************/
void process()
{
  static uint32_t lastGPStick = 0;
  uint32_t startTime = millis();

  CBuffer* buffer = bufman.getFree();
  buffer->state = BUFFER_STATE_FILLING;

#if ENABLE_OBD
  // معالجة طلبات DTC المؤجلة - خارج أي معاملة OBD جارية
  // (القراءة داخل processBLE() أثناء معاملة OBD كانت تفسد بيانات UART)
  if (dtcRefreshRequested && state.check(STATE_OBD_READY)) {
    memset(dtc, 0, sizeof(dtc));
    obd.readDTC(dtc, sizeof(dtc) / sizeof(dtc[0]));
    dtcRefreshRequested = false;
  }
#endif

#if ENABLE_OBD
  // OBDRESET / PROTO= / DETECT FULL from the app (5.2.0)
  if (obdResetRequested) {
    obdResetRequested = false;
    detResetSession();
  }
  // process OBD data if connected
  if (state.check(STATE_OBD_READY)) {
    processOBD(buffer);
    if (obd.errors >= MAX_OBD_ERRORS) {
      monOnObdErrors();
      // 5.2.0: same protocol first, then the automatic search (was obd.init())
      if (!detRecoverSession()) {
        Serial.println("[OBD] ECU OFF");
        state.clear(STATE_OBD_READY | STATE_WORKING);
        return;
      }
    }
  } else {
    // 5.2.0: scheduled detection rounds instead of obd.init(PROTO_AUTO, true)
    // on every cycle (see detDue())
    uint8_t mode = detDue();
    if (mode != DET_MODE_NONE && detRun(mode) >= 0) {
      state.set(STATE_OBD_READY);
      Serial.println("[OBD] ECU ON");
    }
  }
#endif

  if (rssi != rssiLast) {
    int val = (rssiLast = rssi);
    buffer->add(PID_CSQ, ELEMENT_INT32, &val, sizeof(val));
  }
#if ENABLE_OBD
  if (sys.devType > 12) {
    batteryVoltage = (float)(analogRead(A0) * 45) / 4095;
  } else {
    batteryVoltage = obd.getVoltage();
  }
  if (batteryVoltage) {
    uint16_t v = batteryVoltage * 100;
    buffer->add(PID_BATTERY_VOLTAGE, ELEMENT_UINT16, &v, sizeof(v));
  }
#endif

#if LOG_EXT_SENSORS
  processExtInputs(buffer);
#endif

#if ENABLE_MEMS
  processMEMS(buffer);
#endif

  bool success = processGPS(buffer);
#if GNSS_RESET_TIMEOUT
  if (success) {
    lastGPStick = millis();
    state.set(STATE_GPS_ONLINE);
  } else {
    if (millis() - lastGPStick > GNSS_RESET_TIMEOUT * 1000) {
      sys.gpsEnd();
      state.clear(STATE_GPS_ONLINE | STATE_GPS_READY);
      delay(20);
      if (initGPS()) state.set(STATE_GPS_READY);
      lastGPStick = millis();
    }
  }
#endif

  if (!state.check(STATE_MEMS_READY)) {
    deviceTemp = readChipTemperature();
  }
  buffer->add(PID_DEVICE_TEMP, ELEMENT_INT32, &deviceTemp, sizeof(deviceTemp));

  buffer->timestamp = millis();
  buffer->state = BUFFER_STATE_FILLED;

  // display file buffer stats
  if (startTime - lastStatsTime >= 3000) {
    bufman.printStats();
    lastStatsTime = startTime;
  }

#if STORAGE != STORAGE_NONE
  if (state.check(STATE_STORAGE_READY)) {
    buffer->serialize(logger);
    uint16_t sizeKB = (uint16_t)(logger.size() >> 10);
    if (sizeKB != lastSizeKB) {
      logger.flush();
      lastSizeKB = sizeKB;
      Serial.print("[FILE] ");
      Serial.print(sizeKB);
      Serial.println("KB");
    }
  }
#endif

  const int dataIntervals[] = DATA_INTERVAL_TABLE;
#if ENABLE_OBD || ENABLE_MEMS
  // motion adaptive data interval control
  const uint16_t stationaryTime[] = STATIONARY_TIME_TABLE;
  unsigned int motionless = (millis() - lastMotionTime) / 1000;
  bool stationary = true;
  for (byte i = 0; i < sizeof(stationaryTime) / sizeof(stationaryTime[0]); i++) {
    dataInterval = dataIntervals[i];
    if (motionless < stationaryTime[i] || stationaryTime[i] == 0) {
      stationary = false;
      break;
    }
  }
  if (stationary) {
    // stationery timeout
    Serial.print("Stationary for ");
    Serial.print(motionless);
    Serial.println(" secs");
    // trip ended, go into standby
    state.clear(STATE_WORKING);
    return;
  }
#else
  dataInterval = dataIntervals[0];
#endif
  do {
    long t = dataInterval - (millis() - startTime);
    if (t < 0) t = 0;
#if ENABLE_OBD
    // 5.3.0: receive-only listening, outside any OBD transaction
    uint32_t due = monWait();
    if (due < (uint32_t)t) t = due;
#endif
    processBLE(t);
#if ENABLE_OBD
    monPoll();
#endif
  } while (millis() - startTime < dataInterval);
}

bool initCell(bool quick = false)
{
  Serial.println("[CELL] Activating...");
  // power on network module
  if (!teleClient.cell.begin(&sys)) {
    Serial.println("[CELL] No supported module");
#if ENABLE_OLED
    oled.println("No Cell Module");
#endif
    return false;
  }
  if (quick) return true;
#if ENABLE_OLED
    oled.print(teleClient.cell.deviceName());
    oled.println(" OK\r");
    oled.print("IMEI:");
    oled.println(teleClient.cell.IMEI);
#endif
  Serial.print("CELL:");
  Serial.println(teleClient.cell.deviceName());
  if (!teleClient.cell.checkSIM(SIM_CARD_PIN)) {
    Serial.println("NO SIM CARD");
    //return false;
  }
  Serial.print("IMEI:");
  Serial.println(teleClient.cell.IMEI);
  Serial.println("[CELL] Searching...");
  if (*apn) {
    Serial.print("APN:");
    Serial.println(apn);
  }
  if (teleClient.cell.setup(apn, APN_USERNAME, APN_PASSWORD)) {
    netop = teleClient.cell.getOperatorName();
    if (netop.length()) {
      Serial.print("Operator:");
      Serial.println(netop);
#if ENABLE_OLED
      oled.println(op);
#endif
    }

#if GNSS == GNSS_CELLULAR
    if (teleClient.cell.setGPS(true)) {
      Serial.println("CELL GNSS:OK");
    }
#endif

    ip = teleClient.cell.getIP();
    if (ip.length()) {
      Serial.print("[CELL] IP:");
      Serial.println(ip);
#if ENABLE_OLED
      oled.print("IP:");
      oled.println(ip);
#endif
    }
    state.set(STATE_CELL_CONNECTED);
  } else {
    char *p = strstr(teleClient.cell.getBuffer(), "+CPSI:");
    if (p) {
      char *q = strchr(p, '\r');
      if (q) *q = 0;
      Serial.print("[CELL] ");
      Serial.println(p + 7);
#if ENABLE_OLED
      oled.println(p + 7);
#endif
    } else {
      Serial.print(teleClient.cell.getBuffer());
    }
  }
  timeoutsNet = 0;
  return state.check(STATE_CELL_CONNECTED);
}

/*******************************************************************************
  Initializing network, maintaining connection and doing transmissions
*******************************************************************************/
void telemetry(void* inst)
{
  uint32_t lastRssiTime = 0;
  uint8_t connErrors = 0;
  CStorageRAM store;
  store.init(
#if BOARD_HAS_PSRAM
    (char*)heap_caps_malloc(SERIALIZE_BUFFER_SIZE, MALLOC_CAP_SPIRAM),
#else
    (char*)malloc(SERIALIZE_BUFFER_SIZE),
#endif
    SERIALIZE_BUFFER_SIZE
  );
  teleClient.reset();

  for (;;) {
    if (state.check(STATE_STANDBY)) {
      if (state.check(STATE_CELL_CONNECTED) || state.check(STATE_WIFI_CONNECTED)) {
        teleClient.shutdown();
        netop = "";
        ip = "";
        rssi = 0;
      }
      state.clear(STATE_NET_READY | STATE_CELL_CONNECTED | STATE_WIFI_CONNECTED);
      teleClient.reset();
      bufman.purge();

      uint32_t t = millis();
      do {
        delay(1000);
      } while (state.check(STATE_STANDBY) && millis() - t < 1000L * PING_BACK_INTERVAL);
      if (state.check(STATE_STANDBY)) {
        // start ping
#if ENABLE_WIFI
        if (wifiSSID[0]) { 
          Serial.print("[WIFI] Joining SSID:");
          Serial.println(wifiSSID);
          teleClient.wifi.begin(wifiSSID, wifiPassword);
        }
        if (teleClient.wifi.setup()) {
          Serial.println("[WIFI] Ping...");
          teleClient.ping();
        }
        else
#endif
        {
          if (initCell()) {
            Serial.println("[CELL] Ping...");
            teleClient.ping();
          }
        }
        teleClient.shutdown();
        state.clear(STATE_CELL_CONNECTED | STATE_WIFI_CONNECTED);
      }
      continue;
    }

#if ENABLE_WIFI
    if (wifiSSID[0] && !state.check(STATE_WIFI_CONNECTED)) {
      Serial.print("[WIFI] Joining SSID:");
      Serial.println(wifiSSID);
      teleClient.wifi.begin(wifiSSID, wifiPassword);
      teleClient.wifi.setup();
    }
#endif

    while (state.check(STATE_WORKING)) {
#if ENABLE_WIFI
      if (wifiSSID[0]) {
        if (!state.check(STATE_WIFI_CONNECTED) && teleClient.wifi.connected()) {
          ip = teleClient.wifi.getIP();
          if (ip.length()) {
            Serial.print("[WIFI] IP:");
            Serial.println(ip);
          }
          connErrors = 0;
          if (teleClient.connect()) {
            state.set(STATE_WIFI_CONNECTED | STATE_NET_READY);
            beep(50);
            // switch off cellular module when wifi connected
            if (state.check(STATE_CELL_CONNECTED)) {
              teleClient.cell.end();
              state.clear(STATE_CELL_CONNECTED);
              Serial.println("[CELL] Deactivated");
            }
          }
        } else if (state.check(STATE_WIFI_CONNECTED) && !teleClient.wifi.connected()) {
          Serial.println("[WIFI] Disconnected");
          state.clear(STATE_WIFI_CONNECTED);
        }
      }
#endif
      if (!state.check(STATE_WIFI_CONNECTED) && !state.check(STATE_CELL_CONNECTED)) {
        connErrors = 0;
        if (!initCell() || !teleClient.connect()) {
          teleClient.cell.end();
          state.clear(STATE_NET_READY | STATE_CELL_CONNECTED);
          Serial.println("[CELL] Deactivated");
          // avoid turning on/off cellular module too frequently to avoid operator banning
          delay(60000 * 3);
          break;
        }
        Serial.println("[CELL] In service");
        state.set(STATE_NET_READY);
        beep(50);
      }

      if (millis() - lastRssiTime > SIGNAL_CHECK_INTERVAL * 1000) {
#if ENABLE_WIFI
        if (state.check(STATE_WIFI_CONNECTED))
        {
          rssi = teleClient.wifi.RSSI();
        }
        else
#endif
        {
          rssi = teleClient.cell.RSSI();
        }
        if (rssi) {
          Serial.print("RSSI:");
          Serial.print(rssi);
          Serial.println("dBm");
        }
        lastRssiTime = millis();

#if ENABLE_WIFI
        if (wifiSSID[0] && !state.check(STATE_WIFI_CONNECTED)) {
          teleClient.wifi.begin(wifiSSID, wifiPassword);
        }
#endif
      }

      // get data from buffer
      CBuffer* buffer = bufman.getNewest();
      if (!buffer) {
        delay(50);
        continue;
      }
#if SERVER_PROTOCOL == PROTOCOL_UDP
      store.header(devid);
#endif
      store.timestamp(buffer->timestamp);
      buffer->serialize(store);
      bufman.free(buffer);
      store.tailer();
      Serial.print("[DAT] ");
      Serial.println(store.buffer());

      // start transmission
#ifdef PIN_LED
      if (ledMode == 0) digitalWrite(PIN_LED, HIGH);
#endif

      if (teleClient.transmit(store.buffer(), store.length())) {
        // successfully sent
        connErrors = 0;
        showStats();
      } else {
        timeoutsNet++;
        connErrors++;
        printTimeoutStats();
        if (connErrors < MAX_CONN_ERRORS_RECONNECT) {
          // quick reconnect
          teleClient.connect(true);
        }
      }
#ifdef PIN_LED
      if (ledMode == 0) digitalWrite(PIN_LED, LOW);
#endif
      store.purge();

      teleClient.inbound();

      if (state.check(STATE_CELL_CONNECTED) && !teleClient.cell.check(1000)) {
        Serial.println("[CELL] Not in service");
        state.clear(STATE_NET_READY | STATE_CELL_CONNECTED);
        break;
      }

      if (syncInterval > 10000 && millis() - teleClient.lastSyncTime > syncInterval) {
        Serial.println("[NET] Poor connection");
        timeoutsNet++;
        if (!teleClient.connect()) {
          connErrors++;
        }
      }

      if (connErrors >= MAX_CONN_ERRORS_RECONNECT) {
#if ENABLE_WIFI
        if (state.check(STATE_WIFI_CONNECTED)) {
          teleClient.wifi.end();
          state.clear(STATE_NET_READY | STATE_WIFI_CONNECTED);
          break;
        }
#endif
        if (state.check(STATE_CELL_CONNECTED)) {
          teleClient.cell.end();
          state.clear(STATE_NET_READY | STATE_CELL_CONNECTED);
          break;
        }
      }

      if (deviceTemp >= COOLING_DOWN_TEMP) {
        // device too hot, cool down by pause transmission
        Serial.print("HIGH DEVICE TEMP: ");
        Serial.println(deviceTemp);
        bufman.purge();
      }

    }
  }
}

/*******************************************************************************
  Implementing stand-by mode
*******************************************************************************/
void standby()
{
  state.set(STATE_STANDBY);
#if STORAGE != STORAGE_NONE
  if (state.check(STATE_STORAGE_READY)) {
    logger.end();
  }
#endif

#if !GNSS_ALWAYS_ON && GNSS == GNSS_STANDALONE
  if (state.check(STATE_GPS_READY)) {
    Serial.println("[GNSS] OFF");
    sys.gpsEnd(true);
    state.clear(STATE_GPS_READY | STATE_GPS_ONLINE);
    gd = 0;
  }
#endif

  state.clear(STATE_WORKING | STATE_OBD_READY | STATE_STORAGE_READY);
  // this will put co-processor into sleep mode
#if ENABLE_OLED
  oled.print("STANDBY");
  delay(1000);
  oled.clear();
#endif
  Serial.println("STANDBY");
  obd.enterLowPowerMode();
  // the restart after waking up restores both
  setCpuFrequencyMhz(STANDBY_CPU_MHZ);
#if ENABLE_BLE
  ble_set_adv_interval(STANDBY_ADV_INTERVAL, STANDBY_ADV_INTERVAL + 0x20);
#endif
#if ENABLE_MEMS
  calibrateMEMS();
  waitMotion(-1);
#elif ENABLE_OBD
  do {
    delay(5000);
  } while (obd.getVoltage() < JUMPSTART_VOLTAGE);
#else
  delay(5000);
#endif
  Serial.println("WAKEUP");
  sys.resetLink();
#if RESET_AFTER_WAKEUP
#if ENABLE_MEMS
  if (mems) mems->end();  
#endif
  ESP.restart();
#endif  
  state.clear(STATE_STANDBY);
}

/*******************************************************************************
  Tasks to perform in idle/waiting time
*******************************************************************************/
void genDeviceID(char* buf)
{
    uint64_t seed = ESP.getEfuseMac() >> 8;
    for (int i = 0; i < 8; i++, seed >>= 5) {
      byte x = (byte)seed & 0x1f;
      if (x >= 10) {
        x = x - 10 + 'A';
        switch (x) {
          case 'B': x = 'W'; break;
          case 'D': x = 'X'; break;
          case 'I': x = 'Y'; break;
          case 'O': x = 'Z'; break;
        }
      } else {
        x += '0';
      }
      buf[i] = x;
    }
    buf[8] = 0;
}

void showSysInfo()
{
  Serial.print("CPU:");
  Serial.print(ESP.getCpuFreqMHz());
  Serial.print("MHz FLASH:");
  Serial.print(ESP.getFlashChipSize() >> 20);
  Serial.println("MB");
  Serial.print("IRAM:");
  Serial.print(ESP.getHeapSize() >> 10);
  Serial.print("KB");
#if BOARD_HAS_PSRAM
  if (psramInit()) {
    Serial.print(" PSRAM:");
    Serial.print(esp_spiram_get_size() >> 20);
    Serial.print("MB");
  }
#endif
  Serial.println();

  int rtc = rtc_clk_slow_freq_get();
  if (rtc) {
    Serial.print("RTC:");
    Serial.println(rtc);
  }

#if ENABLE_OLED
  oled.clear();
  oled.print("CPU:");
  oled.print(ESP.getCpuFreqMHz());
  oled.print("Mhz ");
  oled.print(getFlashSize() >> 10);
  oled.println("MB Flash");
#endif

  Serial.print("DEVICE ID:");
  Serial.println(devid);
#if ENABLE_OLED
  oled.print("DEVICE ID:");
  oled.println(devid);
#endif
}

void loadConfig()
{
  size_t len;
  len = sizeof(apn);
  apn[0] = 0;
  nvs_get_str(nvs, "CELL_APN", apn, &len);
  if (!apn[0]) {
    strcpy(apn, CELL_APN);
  }

#if ENABLE_WIFI
  len = sizeof(wifiSSID);
  nvs_get_str(nvs, "WIFI_SSID", wifiSSID, &len);
  len = sizeof(wifiPassword);
  nvs_get_str(nvs, "WIFI_PWD", wifiPassword, &len);
#endif
}

/*******************************************************************************
  BLE command processing (application protocol v2, backward compatible with v1)
  See BLUETOOTH_PROTOCOL_SPECIFICATION.md for the full command reference.
*******************************************************************************/
#if ENABLE_BLE
#define BLE_RESP_MAX 400              /* bytes, sent in MTU-sized chunks */
#define PID_CACHE_MAX_AGE_MS 15000    /* older cached PID values are re-read */
#define OBD_PASSTHRU_TIMEOUT 3000     /* ms, modes 01/02/05/06/09 */
#define OBD_PASSTHRU_DTC_TIMEOUT 5000 /* ms, modes 03/07/0A */

static byte bleEcho = 0;
// One deferred command (raw buffer incl. optional #tag:) that needs the OBD
// link but arrived while an OBD transaction was in flight (idleTasks()).
static char* blePendingCmd = 0;

static bool bleIsHex(const char* s, int minLen, int maxLen)
{
  int len = strlen(s);
  if (len < minLen || len > maxLen || (len & 1)) return false;
  for (int i = 0; i < len; i++) {
    if (!isxdigit((unsigned char)s[i])) return false;
  }
  return true;
}

// Copy an ELM-style multi-line reply into `out`: CR/LF runs become a single
// '\n', the '>' prompt and non-printable bytes are dropped, edges trimmed.
// The final '\r' terminator is added by the caller, so a reply never contains
// '\r' before its end and the app can frame responses on '\r'.
static int bleSanitize(const char* in, char* out, int outSize)
{
  int n = 0;
  bool pendingNewline = false;
  if (outSize <= 0) return 0;
  for (const char* p = in; *p && n < outSize - 2; p++) {
    unsigned char c = (unsigned char)*p;
    if (c == '\r' || c == '\n') {
      if (n > 0) pendingNewline = true;
      continue;
    }
    if (c == '>' || c < 0x20 || c > 0x7e) continue;
    if (pendingNewline) {
      out[n++] = '\n';
      pendingNewline = false;
      if (n >= outSize - 2) break;
    }
    out[n++] = (char)c;
  }
  while (n > 0 && (out[n - 1] == ' ' || out[n - 1] == '\n')) n--;
  while (n > 0 && out[0] == ' ') {
    memmove(out, out + 1, n - 1);
    n--;
  }
  out[n] = 0;
  return n;
}

// Returns true and the value when a fresh polled value exists for `pid`.
static bool bleCachedPid(byte pid, int* value)
{
  for (byte i = 0; i < sizeof(obdData) / sizeof(obdData[0]); i++) {
    if (obdData[i].pid == pid) {
      if (obdData[i].ts && millis() - obdData[i].ts < PID_CACHE_MAX_AGE_MS) {
        if (value) *value = obdData[i].value;
        return true;
      }
      return false;
    }
  }
  return false;
}

static bool bleNeedsObdLink(const char* cmd)
{
  if (!strncmp(cmd, "OBD ", 4) || !strncmp(cmd, "OBDH ", 5) ||
      !strncmp(cmd, "UDS ", 4) || !strcmp(cmd, "PROTO?") || !strcmp(cmd, "DTCCLR")) {
    return true;
  }
  if (!memcmp(cmd, "01", 2)) {
    return !bleCachedPid(hex2uint8(cmd + 2), 0);
  }
  return false;
}

// host-test-extract: clear begin
/*
  Clears the fault codes (Mode 04) now, or not at all (5.4.0). Before, the
  request was kept and could run minutes later, and "OK" was sent first.
  OK            every control unit that answered accepted it (44)
  ERR:NO_OBD    no session with the car, or its speed cannot be read
  ERR:MOVING    the speed read just before is above 0
  ERR:REFUSED   a control unit refused (7F 04 xx), often: engine running
  ERR:TIMEOUT   sent, but no clear answer: read the codes to find out
*/
#define OBD_CLEAR_TIMEOUT 10000 /* ms */
static const char* bleClearDtc()
{
  if (!state.check(STATE_OBD_READY) || !obd.link) return "ERR:NO_OBD";
  if (obd.isValidPID(PID_SPEED)) {
    int speed = 0;
    if (!obd.readPID(PID_SPEED, speed)) return "ERR:NO_OBD";
    if (speed > 0) return "ERR:MOVING";
  }
  char rx[128] = {0};
  obd.link->flushInput();
  if (obd.link->sendCommand("04\r", rx, sizeof(rx), OBD_CLEAR_TIMEOUT) <= 0) return "ERR:TIMEOUT";
  bool accepted = false;
  for (char* line = strtok(rx, "\r\n>"); line; line = strtok(0, "\r\n>")) {
    // compare without the spaces, which depend on the protocol settings
    char hex[7];
    int n = 0;
    for (char* p = line; *p && n < 6; p++) if (*p != ' ') hex[n++] = *p;
    hex[n] = 0;
    if (!strncmp(hex, "7F04", 4)) {
      if (strcmp(hex + 4, "78")) return "ERR:REFUSED"; // 78: still working on it
    } else if (!strncmp(hex, "44", 2)) {
      accepted = true;
    }
  }
  return accepted ? "OK" : "ERR:TIMEOUT";
}
// host-test-extract: clear end

// Read-only OBD-II passthrough. Only diagnostic *read* services are allowed:
// 01 live data, 02 freeze frame, 03 stored DTC, 05 O2 test results,
// 06 on-board monitor results, 07 pending DTC, 09 vehicle info, 0A permanent
// DTC. Mode 04 (clear) and 08 (control/actuator tests) are refused.
static int bleObdPassthrough(const char* hex, bool headers, char* out, int outSize)
{
  static const char* allowedModes[] = {"01", "02", "03", "05", "06", "07", "09", "0A"};
  if (!bleIsHex(hex, 2, 12)) return snprintf(out, outSize, "ERR:FORMAT");
  char req[16];
  int len = strlen(hex);
  for (int i = 0; i < len; i++) req[i] = toupper((unsigned char)hex[i]);
  req[len] = 0;
  bool allowed = false;
  for (byte i = 0; i < sizeof(allowedModes) / sizeof(allowedModes[0]); i++) {
    if (!memcmp(req, allowedModes[i], 2)) {
      allowed = true;
      break;
    }
  }
  if (!allowed) return snprintf(out, outSize, "ERR:DENIED");
  if (!state.check(STATE_OBD_READY) || !obd.link) return snprintf(out, outSize, "ERR:NO_OBD");

  bool dtcMode = !memcmp(req, "03", 2) || !memcmp(req, "07", 2) || !memcmp(req, "0A", 2);
  req[len] = '\r';
  req[len + 1] = 0;
  char rx[256];
  char tmp[32];
  if (headers) obd.link->sendCommand("ATH1\r", tmp, sizeof(tmp), 1000);
  int rxLen = obd.link->sendCommand(req, rx, sizeof(rx),
      dtcMode ? OBD_PASSTHRU_DTC_TIMEOUT : OBD_PASSTHRU_TIMEOUT);
  // always restore the header mode expected by COBD::readPID()
  if (headers) obd.link->sendCommand("ATH0\r", tmp, sizeof(tmp), 1000);
  if (rxLen <= 0) return snprintf(out, outSize, "ERR:TIMEOUT");
  rx[rxLen < (int)sizeof(rx) ? rxLen : (int)sizeof(rx) - 1] = 0;
  int n = bleSanitize(rx, out, outSize);
  return n > 0 ? n : snprintf(out, outSize, "ERR:EMPTY");
}

// Asks the co-processor which protocol it negotiated (ELM327 ATDPN/ATDP).
static int bleProtocolQuery(char* out, int outSize)
{
  if (!state.check(STATE_OBD_READY) || !obd.link) return snprintf(out, outSize, "ERR:NO_OBD");
  char rx[64];
  char dpn[24] = {0};
  char dp[48] = {0};
  int len = obd.link->sendCommand("ATDPN\r", rx, sizeof(rx), 1000);
  if (len > 0) {
    rx[len < (int)sizeof(rx) ? len : (int)sizeof(rx) - 1] = 0;
    bleSanitize(rx, dpn, sizeof(dpn));
  }
  len = obd.link->sendCommand("ATDP\r", rx, sizeof(rx), 1000);
  if (len > 0) {
    rx[len < (int)sizeof(rx) ? len : (int)sizeof(rx) - 1] = 0;
    bleSanitize(rx, dp, sizeof(dp));
  }
  if (!dpn[0] && !dp[0]) return snprintf(out, outSize, "ERR:TIMEOUT");
  for (char* p = dpn; *p; p++) if (*p == '\n' || *p == ';') *p = ' ';
  for (char* p = dp; *p; p++) if (*p == '\n' || *p == ';') *p = ' ';
#if ENABLE_OBD
  // 5.2.0 additive fields: manual selection, last working protocol, bus type
  // and CAN identifier length taken from the ATDP text (not from the ATDPN
  // number, whose 8/9 meaning differs between ELM327 and the Freematics enum)
  int bits = obdCanBitsFromDescription(dp);
  if (!bits) bits = det.bits;
  bool can = strstr(dp, "15765") || strstr(dp, "CAN");
  bool kline = strstr(dp, "9141") || strstr(dp, "14230") || strstr(dp, "KWP");
  char sel[6], cached[4];
  if (det.selected == PROTO_AUTO) strcpy(sel, "AUTO"); else detProtoText(det.selected, sel, sizeof(sel));
  detProtoText(det.cached == PROTO_AUTO ? -1 : det.cached, cached, sizeof(cached));
  return snprintf(out, outSize, "DPN=%s;DP=%s;SEL=%s;CACHED=%s;BUS=%s;BITS=%d", dpn[0] ? dpn : "?",
    dp[0] ? dp : "?", sel, cached, can ? "CAN" : kline ? "K" : "?", bits);
#else
  return snprintf(out, outSize, "DPN=%s;DP=%s", dpn[0] ? dpn : "?", dp[0] ? dp : "?");
#endif
}

// Experimental, read-only UDS (ISO 14229) request to ONE physical ECU address
// on 11-bit ISO 15765-4 CAN. Only 0x19 0x01/0x02 (read DTC information) and
// 0x22 (read data by identifier) are accepted, only for the standard OBD
// request IDs 7E0..7E7 (no address scanning, no session changes, no security
// access, no writes). Format: "UDS 7E0 1902FF".
static int bleUdsRequest(const char* args, char* out, int outSize)
{
  if (strlen(args) != 10 || args[3] != ' ') return snprintf(out, outSize, "ERR:FORMAT");
  char hdr[4] = {args[0], (char)toupper((unsigned char)args[1]), args[2], 0};
  if (hdr[0] != '7' || hdr[1] != 'E' || hdr[2] < '0' || hdr[2] > '7') {
    return snprintf(out, outSize, "ERR:DENIED");
  }
  const char* hex = args + 4;
  if (!bleIsHex(hex, 6, 6)) return snprintf(out, outSize, "ERR:FORMAT");
  byte service = hex2uint8(hex);
  byte sub = hex2uint8(hex + 2);
  bool allowed = (service == 0x19 && (sub == 0x01 || sub == 0x02)) || service == 0x22;
  if (!allowed) return snprintf(out, outSize, "ERR:DENIED");
  if (!state.check(STATE_OBD_READY) || !obd.link) return snprintf(out, outSize, "ERR:NO_OBD");

  char rx[256];
  char tmp[64];
  char proto[48] = {0};
  // 5.2.0: the session must be 11-bit CAN. 5.1.0 accepted ATDPN '6' or '8',
  // but 8 is CAN 29-bit 250k in the Freematics protocol enum (8 = 11/250 only
  // in ELM327 numbering), so the ATDP text ("... (CAN 11/500)") decides; the
  // number is used only when the text carries no identifier length.
  int len = obd.link->sendCommand("ATDP\r", tmp, sizeof(tmp), 1000);
  if (len > 0) {
    tmp[len < (int)sizeof(tmp) ? len : (int)sizeof(tmp) - 1] = 0;
    bleSanitize(tmp, proto, sizeof(proto));
  }
  int bits = obdCanBitsFromDescription(proto);
#if ENABLE_OBD
  if (!bits) bits = det.bits;
#endif
  if (!bits) {
    len = obd.link->sendCommand("ATDPN\r", tmp, sizeof(tmp), 1000);
    if (len > 0) {
      tmp[len < (int)sizeof(tmp) ? len : (int)sizeof(tmp) - 1] = 0;
      bleSanitize(tmp, proto, sizeof(proto));
    }
    // "6"/"A6" is CAN 11-bit 500k in both numberings
    char last = 0;
    for (char* p = proto; *p; p++) if (isxdigit((unsigned char)*p)) last = toupper((unsigned char)*p);
    if (last == '6') bits = 11;
  }
  if (bits != 11) return snprintf(out, outSize, "ERR:PROTOCOL");

  char req[24];
  snprintf(req, sizeof(req), "ATSH %s\r", hdr);
  obd.link->sendCommand(req, tmp, sizeof(tmp), 1000);
  snprintf(req, sizeof(req), "%s\r", hex);
  for (char* p = req; *p; p++) *p = toupper((unsigned char)*p);
  int rxLen = obd.link->sendCommand(req, rx, sizeof(rx), OBD_PASSTHRU_TIMEOUT);
  // restore the functional (broadcast) OBD request header
  obd.link->sendCommand("ATSH 7DF\r", tmp, sizeof(tmp), 1000);
  if (rxLen <= 0) return snprintf(out, outSize, "ERR:TIMEOUT");
  rx[rxLen < (int)sizeof(rx) ? rxLen : (int)sizeof(rx) - 1] = 0;
  int n = bleSanitize(rx, out, outSize);
  return n > 0 ? n : snprintf(out, outSize, "ERR:EMPTY");
}

static void bleSendBusy(char* raw, const char* tag)
{
  char buf[24];
  int n = tag[0] ? snprintf(buf, sizeof(buf), "#%s:ERR:BUSY\r", tag) : snprintf(buf, sizeof(buf), "ERR:BUSY\r");
  ble_send_response(buf, n, raw);
}

// host-test-extract: commands begin
#if ENABLE_OBD
/*
 * Vehicle protocol detection commands (5.2.0). None of them touches the OBD
 * link: they report state or queue a request that process() carries out, so
 * they are answered at once, also while a detection round is running.
 */
// DET? - detection state and progress
static int detStatus(char* out, int outSize)
{
  char active[4], sel[6], cached[4], hint[4], tried[4];
  detProtoText(det.active, active, sizeof(active));
  if (det.selected == PROTO_AUTO) strcpy(sel, "AUTO"); else detProtoText(det.selected, sel, sizeof(sel));
  detProtoText(det.cached == PROTO_AUTO ? -1 : det.cached, cached, sizeof(cached));
  detProtoText(det.hint == PROTO_AUTO ? -1 : det.hint, hint, sizeof(hint));
  bool running = det.state == DET_RUNNING;
  detProtoText(running ? det.proto : -1, tried, sizeof(tried));
  uint32_t now = millis();
  long next = -1;   // ms until the next automatic round, -1 = none planned
  if (!running && !state.check(STATE_OBD_READY) && !state.check(STATE_STANDBY)) {
    long wait = DET_RETRY_INTERVAL - (long)(now - det.lastRoundEnd);
    next = detRequestMode != DET_MODE_NONE || wait < 0 ? 0 : wait;
  }
  // PIDs 01-20 the ECU reported in its 0100 answer (the library presets
  // unanswered ranges to "all supported", so only this range is reported)
  char pid00[10] = "-";
  if (state.check(STATE_OBD_READY)) {
    snprintf(pid00, sizeof(pid00), "%02X%02X%02X%02X", obd.pidmap[0], obd.pidmap[1], obd.pidmap[2], obd.pidmap[3]);
  }
  char desc[40];
  obdExcerpt(det.desc, desc, sizeof(desc));
  return snprintf(out, outSize,
    "DET=%s;MODE=%s;ROUND=%u;STEP=%u;STEPS=%u;TRY=%s;PASS=%s;T=%lu;ARES=%s;"
    "ECU=%d;ACTIVE=%s;AUTO=%d;BITS=%u;SEL=%s;CACHED=%s;HINT=%s;LAST=%s;LASTMS=%lu;"
    "FAILS=%u;NEXT=%ld;PID00=%s;V=%.1f;DESC=%s",
    DET_STATE_NAMES[det.state], DET_MODE_NAMES[det.mode], det.round,
    running ? det.index + 1 : 0, det.count, tried, running ? obdPassName(det.pass) : "-",
    running ? (unsigned long)(now - det.roundStart) : 0UL,
    det.attempts ? obdInitResultName(det.attemptResult) : "-",
    state.check(STATE_OBD_READY) ? 1 : 0, active, det.activeAuto ? 1 : 0, det.bits,
    sel, cached, hint, obdInitResultName(det.lastResult), (unsigned long)det.lastDuration,
    det.failedRounds, next, pid00, batteryVoltage,
    desc[0] ? desc : "-");
}

// PROTOS? - protocols this firmware can use, with their bus and init method.
// J1850 PWM/VPW are listed as not supported: the ONE+ has no J1850 transceiver.
static int detProtocols(char* out, int outSize)
{
  int n = snprintf(out, outSize, "PROTOS=");
  for (unsigned i = 0; i < OBD_PROTOCOL_COUNT && n < outSize; i++) {
    const OBD_PROTOCOL_INFO* info = &OBD_PROTOCOL_TABLE[i];
    char flags[4];
    int f = 0;
    if (info->flags & OBD_PF_AUTO_CANDIDATE) flags[f++] = 'A';
    if (info->flags & OBD_PF_MANUAL) flags[f++] = 'M';
    if (info->flags & OBD_PF_EXPERIMENTAL) flags[f++] = 'X';
    flags[f] = 0;
    n += snprintf(out + n, outSize - n, "%s%X:%s:%s:%lu:%s:%s", i ? "," : "", info->id, info->code,
      info->bus == OBD_BUS_CAN ? "CAN" : info->bus == OBD_BUS_KLINE ? "K" : "-",
      (unsigned long)info->baud, info->init, flags);
  }
  if (n < outSize) n += snprintf(out + n, outSize - n, ";NOTSUP=J1850_PWM,J1850_VPW");
  return n;
}

static int detLogFormat(const DET_LOG_ENTRY* e, char* out, int outSize)
{
  char proto[4];
  detProtoText(e->proto, proto, sizeof(proto));
  if (e->kind == 'E') {
    return snprintf(out, outSize, "#%lu,T=%lu,R=%u,K=E,P=%s,M=%s,RES=%s,N=%u,D=%lu,V=%u.%u,RX=%s",
      (unsigned long)e->seq, (unsigned long)e->t, e->round, proto,
      e->pass < sizeof(DET_MODE_NAMES) / sizeof(DET_MODE_NAMES[0]) ? DET_MODE_NAMES[e->pass] : "?",
      obdInitResultName(e->result), e->count, (unsigned long)e->durationMs,
      e->voltage / 10, e->voltage % 10, e->reply[0] ? e->reply : "-");
  }
  return snprintf(out, outSize, "#%lu,T=%lu,R=%u,K=A,P=%s,PS=%s,Q=01%02X,RES=%s,PR=%u,RT=%u,D=%lu,X=%X/%X,RX=%s",
    (unsigned long)e->seq, (unsigned long)e->t, e->round, proto, obdPassName(e->pass), e->query,
    obdInitResultName(e->result), e->count, e->responseMs, (unsigned long)e->durationMs,
    e->extra & 0xF, e->extra >> 4, e->reply[0] ? e->reply : "-");
}

// DETLOG? [from] - detection log entries with sequence number >= from, as
// many as fit in one reply; header "DETLOG=<first>-<end>;NEXT=<n>;NOW=<ms>",
// NEXT = sequence number to ask for next (= end when complete).
static int detLogDump(const char* arg, char* out, int outSize)
{
  uint32_t first = detLogSeq > DET_LOG_SIZE ? detLogSeq - DET_LOG_SIZE : 0;
  uint32_t from = first;
  if (*arg) {
    char* end = 0;
    unsigned long v = strtoul(arg, &end, 10);
    if (!end || *end) return snprintf(out, outSize, "ERR:FORMAT");
    if (v > from) from = v > detLogSeq ? detLogSeq : v;
  }
  // the header is ~60 bytes; find how many entries fit after it
  char line[160];
  int used = 64;
  uint32_t next = from;
  for (; next < detLogSeq; next++) {
    int len = detLogFormat(&detLog[next % DET_LOG_SIZE], line, sizeof(line));
    if (len >= (int)sizeof(line)) len = sizeof(line) - 1;
    if (used + 1 + len >= outSize - 2) break;
    used += 1 + len;
  }
  int n = snprintf(out, outSize, "DETLOG=%lu-%lu;NEXT=%lu;NOW=%lu", (unsigned long)first,
    (unsigned long)detLogSeq, (unsigned long)next, millis());
  for (uint32_t seq = from; seq < next && n < outSize - 1; seq++) {
    out[n++] = '\n';
    int len = detLogFormat(&detLog[seq % DET_LOG_SIZE], out + n, outSize - n);
    n += len < outSize - n ? len : outSize - n - 1;
  }
  return n;
}

static bool detParseProtocol(const char* arg, uint8_t* proto)
{
  if (!strcmp(arg, "AUTO")) {
    *proto = PROTO_AUTO;
    return true;
  }
  int len = strlen(arg);
  if (len < 1 || len > 2) return false;
  for (int i = 0; i < len; i++) if (!isxdigit((unsigned char)arg[i])) return false;
  *proto = (uint8_t)strtoul(arg, 0, 16);
  return true;
}

// DETECT (retry now) / DETECT FULL (restart detection with every protocol)
static int detRequest(bool full, char* out, int outSize)
{
  if (state.check(STATE_STANDBY)) return snprintf(out, outSize, "ERR:STANDBY");
  if (state.check(STATE_OBD_READY)) {
    if (!full) return snprintf(out, outSize, "OK:CONNECTED");
    detRequestMode = DET_MODE_USER_FULL;
    obdResetRequested = true;
    return snprintf(out, outSize, "OK");
  }
  if (det.state == DET_RUNNING) {
    if (!full || det.mode == DET_MODE_USER_FULL) return snprintf(out, outSize, "OK:RUNNING");
    detAbortRequested = true;
  }
  detRequestMode = full ? DET_MODE_USER_FULL : DET_MODE_USER;
  return snprintf(out, outSize, "OK");
}

// PROTO=<hex id>|AUTO - manual protocol selection (persisted)
static int detSelect(const char* arg, char* out, int outSize)
{
  uint8_t proto;
  if (!detParseProtocol(arg, &proto)) return snprintf(out, outSize, "ERR:FORMAT");
  if (!detProtocolAllowed(proto, true)) return snprintf(out, outSize, "ERR:UNSUPPORTED");
  bool changed = proto != det.selected;
  det.selected = proto;
  bool saved = detSaveU8("OBD_PSEL", proto);
  if (changed && !state.check(STATE_STANDBY)) {
    if (state.check(STATE_OBD_READY)) {
      // a working session is kept when switching to automatic or to the
      // protocol already in use
      if (proto != PROTO_AUTO && (int)proto != det.active) obdResetRequested = true;
    } else {
      if (det.state == DET_RUNNING) detAbortRequested = true;
      detRequestMode = DET_MODE_USER;
    }
  }
  return snprintf(out, outSize, saved ? "OK" : "OK:VOLATILE");
}

// PROTOCLR - forget the manual selection, the last working protocol and the hint
static int detClear(char* out, int outSize)
{
  det.selected = PROTO_AUTO;
  det.cached = PROTO_AUTO;
  det.hint = PROTO_AUTO;
  bool ok = detEraseKey("OBD_PSEL");
  ok = detEraseKey("OBD_PLAST") && ok;
  return snprintf(out, outSize, ok ? "OK" : "ERR:NVS");
}

// PHINT=<hex id>|AUTO - protocol the app last saw on this vehicle; tried
// first by the following rounds (not persisted, never overrides PROTO=)
static int detHint(const char* arg, char* out, int outSize)
{
  uint8_t proto;
  if (!detParseProtocol(arg, &proto)) return snprintf(out, outSize, "ERR:FORMAT");
  if (proto != PROTO_AUTO && !detProtocolAllowed(proto, false)) return snprintf(out, outSize, "ERR:UNSUPPORTED");
  det.hint = proto;
  return snprintf(out, outSize, "OK");
}
#endif
// host-test-extract: commands end

static void bleHandleCommand(char* raw, bool obdSafe)
{
  char* cmd = raw;
  char tag[8] = {0};
  char *p = strchr(cmd, '\r');
  if (p) *p = 0;
  p = strchr(cmd, '\n');
  if (p) *p = 0;

  // optional request tag "#<1-6 alnum>:" echoed back as reply prefix (v2)
  if (cmd[0] == '#') {
    char* colon = strchr(cmd, ':');
    int tagLen = colon ? (int)(colon - cmd - 1) : 0;
    bool valid = tagLen >= 1 && tagLen <= 6;
    for (int i = 1; valid && i <= tagLen; i++) {
      if (!isalnum((unsigned char)cmd[i])) valid = false;
    }
    if (valid) {
      memcpy(tag, cmd + 1, tagLen);
      tag[tagLen] = 0;
      cmd = colon + 1;
    }
  }

  if (!obdSafe && bleNeedsObdLink(cmd)) {
    if (!blePendingCmd) {
      // answered from processBLE() once the current OBD transaction ends
      blePendingCmd = raw;
      Serial.print("[BLE] deferred ");
      Serial.println(cmd);
    } else {
      bleSendBusy(raw, tag);
    }
    return;
  }

  char buf[BLE_RESP_MAX];
  int bufsize = sizeof(buf);
  int n = 0;
  if (tag[0]) n += snprintf(buf + n, bufsize - n, "#%s:", tag);
  if (bleEcho) n += snprintf(buf + n, bufsize - n, "%s\r", cmd);
  Serial.print("[BLE] ");
  Serial.print(cmd);
  if (!strcmp(cmd, "UPTIME") || !strcmp(cmd, "TICK")) {
    n += snprintf(buf + n, bufsize - n, "%lu", millis());
  } else if (!strcmp(cmd, "BATT")) {
    n += snprintf(buf + n, bufsize - n, "%.2f", (float)(analogRead(A0) * 42) / 4095);
  } else if (!strcmp(cmd, "RESET")) {
#if STORAGE
    logger.end();
#endif
    ESP.restart();
    // never reach here
  } else if (!strcmp(cmd, "OFF")) {
    state.set(STATE_STANDBY);
    state.clear(STATE_WORKING);
    n += snprintf(buf + n, bufsize - n, "OK");
  } else if (!strcmp(cmd, "ON")) {
    state.clear(STATE_STANDBY);
    n += snprintf(buf + n, bufsize - n, "OK");
  } else if (!strcmp(cmd, "ON?")) {
    n += snprintf(buf + n, bufsize - n, "%u", state.check(STATE_STANDBY) ? 0 : 1);
  } else if (!strcmp(cmd, "APN?")) {
    n += snprintf(buf + n, bufsize - n, "%s", *apn ? apn : "DEFAULT");
  } else if (!strncmp(cmd, "APN=", 4)) {
    n += snprintf(buf + n, bufsize - n, nvs_set_str(nvs, "CELL_APN", strcmp(cmd + 4, "DEFAULT") ? cmd + 4 : "") == ESP_OK ? "OK" : "ERR");
    loadConfig();
  } else if (!strcmp(cmd, "NET_OP")) {
    if (state.check(STATE_WIFI_CONNECTED)) {
#if ENABLE_WIFI
      n += snprintf(buf + n, bufsize - n, "%s", wifiSSID[0] ? wifiSSID : "-");
#endif
    } else {
      snprintf(buf + n, bufsize - n, "%s", netop.length() ? netop.c_str() : "-");
      char *p = strchr(buf + n, ' ');
      if (p) *p = 0;
      n += strlen(buf + n);
    }
  } else if (!strcmp(cmd, "NET_IP")) {
    n += snprintf(buf + n, bufsize - n, "%s", ip.length() ? ip.c_str() : "-");
  } else if (!strcmp(cmd, "NET_PACKET")) {
      n += snprintf(buf + n, bufsize - n, "%u", teleClient.txCount);
  } else if (!strcmp(cmd, "NET_DATA")) {
      n += snprintf(buf + n, bufsize - n, "%u", teleClient.txBytes);
  } else if (!strcmp(cmd, "NET_RATE")) {
      n += snprintf(buf + n, bufsize - n, "%u", teleClient.startTime ? (unsigned int)((uint64_t)(teleClient.txBytes + teleClient.rxBytes) * 3600 / (millis() - teleClient.startTime)) : 0);
  } else if (!strcmp(cmd, "RSSI")) {
    n += snprintf(buf + n, bufsize - n, "%d", rssi);
#if ENABLE_WIFI
  } else if (!strcmp(cmd, "SSID?")) {
    n += snprintf(buf + n, bufsize - n, "%s", wifiSSID[0] ? wifiSSID : "-");
  } else if (!strncmp(cmd, "SSID=", 5)) {
    const char* p = cmd + 5;
    n += snprintf(buf + n, bufsize - n, nvs_set_str(nvs, "WIFI_SSID", strcmp(p, "-") ? p : "") == ESP_OK ? "OK" : "ERR");
    loadConfig();
  } else if (!strcmp(cmd, "WPWD?")) {
    n += snprintf(buf + n, bufsize - n, "%s", wifiPassword[0] ? "SET" : "-"); // never the password itself (5.4.0)
  } else if (!strncmp(cmd, "WPWD=", 5)) {
    const char* p = cmd + 5;
    n += snprintf(buf + n, bufsize - n, nvs_set_str(nvs, "WIFI_PWD", strcmp(p, "-") ? p : "") == ESP_OK ? "OK" : "ERR");
    loadConfig();
#else
  } else if (!strcmp(cmd, "SSID?") || !strcmp(cmd, "WPWD?")) {
    n += snprintf(buf + n, bufsize - n, "-");
#endif
#if ENABLE_MEMS
  } else if (!strcmp(cmd, "TEMP")) {
    n += snprintf(buf + n, bufsize - n, "%d", (int)deviceTemp);
  } else if (!strcmp(cmd, "ACC")) {
    n += snprintf(buf + n, bufsize - n, "%.1f/%.1f/%.1f", acc[0], acc[1], acc[2]);
  } else if (!strcmp(cmd, "GYRO")) {
    n += snprintf(buf + n, bufsize - n, "%.1f/%.1f/%.1f", gyr[0], gyr[1], gyr[2]);
  } else if (!strcmp(cmd, "GF")) {
    n += snprintf(buf + n, bufsize - n, "%f", (float)sqrt(acc[0]*acc[0] + acc[1]*acc[1] + acc[2]*acc[2]));
#endif
  } else if (!strcmp(cmd, "ATE0")) {
    bleEcho = 0;
    n += snprintf(buf + n, bufsize - n, "OK");
  } else if (!strcmp(cmd, "ATE1")) {
    bleEcho = 1;
    n += snprintf(buf + n, bufsize - n, "OK");
  } else if (!strcmp(cmd, "FS")) {
    n += snprintf(buf + n, bufsize - n, "%u",
#if STORAGE == STORAGE_NONE
    0
#else
    logger.size()
#endif
      );
  // ---------------- protocol v2 commands ----------------
  } else if (!strcmp(cmd, "VER?")) {
    n += snprintf(buf + n, bufsize - n, "FW=%s %s;BLEP=%d;BUILD=%s",
        FIRMWARE_NAME, FIRMWARE_VERSION, BLE_PROTOCOL_VERSION, __DATE__);
  } else if (!strcmp(cmd, "CAP?")) {
    n += snprintf(buf + n, bufsize - n,
        "BLEP=%d;OBD=%d;GNSS=%d;MEMS=%d;STORAGE=%d;WIFI=%d;DEV=%u;MTU=%d;TAGS=1;"
        "CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS%s;OBDMODES=01,02,03,05,06,07,09,0A;"
        "UDS=1901,1902,22;MAXRESP=%d",
        BLE_PROTOCOL_VERSION, ENABLE_OBD ? 1 : 0, GNSS != GNSS_NONE ? 1 : 0,
        ENABLE_MEMS ? 1 : 0, STORAGE != STORAGE_NONE ? 1 : 0, ENABLE_WIFI ? 1 : 0,
        (unsigned int)sys.devType, ble_get_mtu(),
        ENABLE_OBD ? ",DET?,PROTOS?,DETLOG?,DETECT,OBDRESET,PROTO=,PROTOCLR,PHINT=,MON?" : "",
        BLE_RESP_MAX);
  } else if (!strcmp(cmd, "STAT?")) {
    n += snprintf(buf + n, bufsize - n,
        "OBD=%d;STBY=%d;WORK=%d;GPS=%d;MEMS=%d;STOR=%d;V=%.2f;UP=%lu;OBDERR=%u;OBDTO=%u;VIN=%d"
#if ENABLE_OBD
        ";DET=%s;PROTO=%X"
#endif
        ";RST=%d",
        state.check(STATE_OBD_READY) ? 1 : 0, state.check(STATE_STANDBY) ? 1 : 0,
        state.check(STATE_WORKING) ? 1 : 0, state.check(STATE_GPS_READY) ? 1 : 0,
        state.check(STATE_MEMS_READY) ? 1 : 0, state.check(STATE_STORAGE_READY) ? 1 : 0,
        batteryVoltage, millis(), (unsigned int)obd.errors, (unsigned int)timeoutsOBD,
        vin[0] ? 1 : 0
#if ENABLE_OBD
        , DET_STATE_NAMES[det.state], det.active >= 0 ? (unsigned int)det.active : 0xFFu
#endif
        , (int)esp_reset_reason());
  } else if (!strcmp(cmd, "PROTO?")) {
    n += bleProtocolQuery(buf + n, bufsize - n);
  } else if (!strncmp(cmd, "OBDH ", 5)) {
    n += bleObdPassthrough(cmd + 5, true, buf + n, bufsize - n);
  } else if (!strncmp(cmd, "OBD ", 4)) {
    n += bleObdPassthrough(cmd + 4, false, buf + n, bufsize - n);
  } else if (!strncmp(cmd, "UDS ", 4)) {
    n += bleUdsRequest(cmd + 4, buf + n, bufsize - n);
#if ENABLE_OBD
  // ---------- vehicle protocol detection (5.2.0) ----------
  } else if (!strcmp(cmd, "DET?")) {
    n += detStatus(buf + n, bufsize - n);
  } else if (!strcmp(cmd, "PROTOS?")) {
    n += detProtocols(buf + n, bufsize - n);
  } else if (!strncmp(cmd, "DETLOG?", 7) && (cmd[7] == 0 || cmd[7] == ' ')) {
    n += detLogDump(cmd[7] ? cmd + 8 : "", buf + n, bufsize - n);
  } else if (!strcmp(cmd, "DETECT") || !strcmp(cmd, "DETECT FULL")) {
    n += detRequest(cmd[6] != 0, buf + n, bufsize - n);
  } else if (!strcmp(cmd, "OBDRESET")) {
    if (state.check(STATE_STANDBY)) {
      n += snprintf(buf + n, bufsize - n, "ERR:STANDBY");
    } else {
      if (det.state == DET_RUNNING) detAbortRequested = true;
      obdResetRequested = true;
      n += snprintf(buf + n, bufsize - n, "OK");
    }
  } else if (!strncmp(cmd, "PROTO=", 6)) {
    n += detSelect(cmd + 6, buf + n, bufsize - n);
  } else if (!strcmp(cmd, "PROTOCLR")) {
    n += detClear(buf + n, bufsize - n);
  } else if (!strncmp(cmd, "PHINT=", 6)) {
    n += detHint(cmd + 6, buf + n, bufsize - n);
  // ---------- receive-only body signals (5.3.0) ----------
  } else if (!strncmp(cmd, "MON", 3)) {
    n += monCommand(cmd, buf + n, bufsize - n);
#endif
  // -------------------------------------------------------
  } else if (!memcmp(cmd, "01", 2)) {
    // v1 behaviour: firmware-normalised decimal value. v2 change: a cached
    // value is only used when it was actually read within the last
    // PID_CACHE_MAX_AGE_MS (v1 returned a fabricated "0" for PIDs that were
    // never read, e.g. unsupported ones) and live reads are never nested
    // inside another OBD transaction (see bleNeedsObdLink()).
    byte pid = hex2uint8(cmd + 2);
    int value;
    if (bleCachedPid(pid, &value)) {
      n += snprintf(buf + n, bufsize - n, "%d", value);
    } else if (state.check(STATE_OBD_READY) && (pid == 0 || obd.isValidPID(pid)) && obd.readPID(pid, value)) {
      n += snprintf(buf + n, bufsize - n, "%d", value);
    } else {
      n += snprintf(buf + n, bufsize - n, "N/A");
    }
  } else if (!strcmp(cmd, "VIN")) {
    n += snprintf(buf + n, bufsize - n, "%s", vin[0] ? vin : "N/A");
  } else if (!strcmp(cmd, "LAT") && gd) {
    n += snprintf(buf + n, bufsize - n, "%f", gd->lat);
  } else if (!strcmp(cmd, "LNG") && gd) {
    n += snprintf(buf + n, bufsize - n, "%f", gd->lng);
  } else if (!strcmp(cmd, "ALT") && gd) {
    n += snprintf(buf + n, bufsize - n, "%d", (int)gd->alt);
  } else if (!strcmp(cmd, "SAT") && gd) {
    n += snprintf(buf + n, bufsize - n, "%u", (unsigned int)gd->sat);
  } else if (!strcmp(cmd, "SPD") && gd) {
    n += snprintf(buf + n, bufsize - n, "%d", (int)(gd->speed * 1852 / 1000));
  } else if (!strcmp(cmd, "CRS") && gd) {
    n += snprintf(buf + n, bufsize - n, "%u", (unsigned int)gd->heading);
  } else if (!strcmp(cmd, "03") || !strcmp(cmd, "DTCS?") || !strcmp(cmd, "02")) {
    // [إرسال DTC عبر BLE] إرسال رد وضع 03 القياسي من ذاكرة الأكواد
    // المخزنة (obd.readDTC): "43" + بايت عدد الأكواد + زوج بايتات
    // لكل كود، مثال كودين: "43 02 01 08 01 09" -> P0108، P0109.
    // الصيغة القياسية (عدد + أزواج) تُرسل كما هي للـ Backend للتحليل،
    // وتُفك محلياً في ObdParser.parseDtc في التطبيق.
    // الأمر "02" (قديم v1): يُجاب من نفس ذاكرة الأكواد (dtc[]) ببايت
    // الوضع "42" — هذا ليس إطار تجميد حقيقياً بل نسخة من أكواد وضع 03،
    // ويبقى كما هو للتوافق مع إصدارات التطبيق القديمة فقط. إطار التجميد
    // الحقيقي (Mode 02) متاح في v2 عبر "OBD 020200" و"OBD 02xx00".
    // الأمر "03" بمعناه الحي: يُسجّل طلب قراءة حية يُنفذ في process()
    // خارج معاملة OBD جارية، فيصبح الرد التالي على "03"/"DTCS?" محدثاً.
    byte count = 0;
    while (count < sizeof(dtc) / sizeof(dtc[0]) && dtc[count]) count++;
    int used = n;
    const char* modeByte = !strcmp(cmd, "02") ? "42" : "43";
    used += snprintf(buf + used, bufsize - used, "%s %02X", modeByte,
      (unsigned int)count);
    for (byte i = 0; i < count; i++) {
      if (used >= bufsize - 7) break;  // منع تجاوز buf إطلاقاً
      used += snprintf(buf + used, bufsize - used, " %02X %02X",
        (dtc[i] >> 8) & 0xFF, dtc[i] & 0xFF);
    }
    n = used;
    if (!strcmp(cmd, "03") || !strcmp(cmd, "02")) {
      dtcRefreshRequested = true;
    }
  } else if (!strcmp(cmd, "DTC?")) {
    // ملخص مضغوط: عدد الأكواد فقط (يترجم دائماً في إشعار واحد)
    byte count = 0;
    while (count < sizeof(dtc) / sizeof(dtc[0]) && dtc[count]) count++;
    n += snprintf(buf + n, bufsize - n, "DTC=%u", (unsigned int)count);
  } else if (!strcmp(cmd, "DTCS>")) {
    // طلب قراءة حية - يُعاد الرد "REQ" فوراً ثم تُنفذ القراءة
    // في process()، إعادة الاستعلام بعد بضع ثوانٍ بـ "03"/"DTC?"/"DTCS?"
    dtcRefreshRequested = true;
    n += snprintf(buf + n, bufsize - n, "REQ");
  } else if (!strcmp(cmd, "DTCCLR")) {
#if ENABLE_OBD
    const char* result = bleClearDtc();
    if (!strcmp(result, "OK")) memset(dtc, 0, sizeof(dtc));
    n += snprintf(buf + n, bufsize - n, "%s", result);
#else
    n += snprintf(buf + n, bufsize - n, "ERR:NO_OBD");
#endif
  } else {
    n += snprintf(buf + n, bufsize - n, "ERROR");
  }
  Serial.print(" -> ");
  Serial.println((p = strchr(buf, '\r')) ? p + 1 : buf);
  if (n > bufsize - 1) n = bufsize - 1;  // snprintf may report truncated length
  if (n < bufsize - 1) {
    buf[n++] = '\r';
  } else {
    n = bufsize - 1;
    buf[n - 1] = '\r';
  }
  buf[n] = 0;
  ble_send_response(buf, n, raw);
}
#endif

void processBLE(int timeout, bool obdSafe)
{
  // every wait of the main loop passes here, also during OBD transactions
  esp_task_wdt_reset();
#if ENABLE_BLE
  if (obdSafe && blePendingCmd) {
    char* deferred = blePendingCmd;
    blePendingCmd = 0;
    bleHandleCommand(deferred, true);
  }
  char* cmd = ble_recv_command(timeout);
  if (!cmd) return;
  bleHandleCommand(cmd, obdSafe);
#else
  if (timeout) delay(timeout);
#endif
}

void setup()
{
  resumeFromDeepSleep();
  delay(500);

  // Initialize NVS
  esp_err_t err = nvs_flash_init();
  if (err == ESP_ERR_NVS_NO_FREE_PAGES || err == ESP_ERR_NVS_NEW_VERSION_FOUND) {
    // NVS partition was truncated and needs to be erased
    // Retry nvs_flash_init
    ESP_ERROR_CHECK(nvs_flash_erase());
    err = nvs_flash_init();
  }
  ESP_ERROR_CHECK( err );
  err = nvs_open("storage", NVS_READWRITE, &nvs);
  if (err == ESP_OK) {
    loadConfig();
  }
  bool nvsReady = err == ESP_OK;

#if ENABLE_OLED
  oled.begin();
  oled.setFontSize(FONT_SIZE_SMALL);
#endif
  // initialize USB serial
  Serial.begin(115200);

  // init LED pin
#ifdef PIN_LED
  pinMode(PIN_LED, OUTPUT);
  if (ledMode == 0) digitalWrite(PIN_LED, HIGH);
#endif

  // generate unique device ID
  genDeviceID(devid);

#if CONFIG_MODE_TIMEOUT
  configMode();
#endif

#if LOG_EXT_SENSORS == 1
  pinMode(PIN_SENSOR1, INPUT);
  pinMode(PIN_SENSOR2, INPUT);
#elif LOG_EXT_SENSORS == 2
  adc1_config_width(ADC_WIDTH_BIT_12);
  adc1_config_channel_atten(ADC1_CHANNEL_0, ADC_ATTEN_DB_11);
  adc1_config_channel_atten(ADC1_CHANNEL_1, ADC_ATTEN_DB_11);
#endif

  // show system information
  showSysInfo();

  bufman.init();
  
  //Serial.print(heap_caps_get_free_size(MALLOC_CAP_SPIRAM) >> 10);
  //Serial.println("KB");

#if ENABLE_OBD
  if (sys.begin()) {
    Serial.print("TYPE:");
    Serial.println(sys.devType);
    obd.begin(sys.link);
#if ENABLE_BLE
    // answer BLE commands while the link waits for slow (K-Line) replies
    if (sys.link) sys.link->setIdleCallback(detLinkIdle);
#endif
  }
  if (nvsReady) detLoadConfig();
#else
  sys.begin(false, true);
#endif

#if ENABLE_MEMS
if (!state.check(STATE_MEMS_READY)) do {
  Serial.print("MEMS:");
  mems = new ICM_42627;
  byte ret = mems->begin();
  if (ret) {
    state.set(STATE_MEMS_READY);
    Serial.println("ICM-42627");
    break;
  }
  delete mems;
  mems = new ICM_20948_I2C;
  ret = mems->begin();
  if (ret) {
    state.set(STATE_MEMS_READY);
    Serial.println("ICM-20948");
    break;
  } 
  delete mems;
  /*
  mems = new MPU9250;
  ret = mems->begin();
  if (ret) {
    state.set(STATE_MEMS_READY);
    Serial.println("MPU-9250");
    break;
  }
  */
  mems = 0;
  Serial.println("NO");
} while (0);
#endif

#if ENABLE_HTTPD
  IPAddress ip;
  if (serverSetup(ip)) {
    Serial.println("HTTPD:");
    Serial.println(ip);
#if ENABLE_OLED
    oled.println(ip);
#endif
  } else {
    Serial.println("HTTPD:NO");
  }
#endif

  state.set(STATE_WORKING);

#if ENABLE_BLE
  // init BLE
  ble_init("FreematicsPlus");
#endif

  startLoopWatchdog();

  // initialize components
  initialize();

#if ENABLE_TELEMETRY
  // initialize network and maintain connection
  subtask.create(telemetry, "telemetry", 2, 8192);
#else
  // the cellular module, if fitted, stays off
  pinMode(PIN_BEE_PWR, OUTPUT);
  digitalWrite(PIN_BEE_PWR, LOW);
#endif

#ifdef PIN_LED
  digitalWrite(PIN_LED, LOW);
#endif
}

void loop()
{
  esp_task_wdt_reset();
  // error handling
  if (!state.check(STATE_WORKING)) {
    standby();
#ifdef PIN_LED
    if (ledMode == 0) digitalWrite(PIN_LED, HIGH);
#endif
    initialize();
#ifdef PIN_LED
    digitalWrite(PIN_LED, LOW);
#endif
    return;
  }

  // collect and log data
  process();
}
