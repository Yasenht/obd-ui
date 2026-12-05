// Host tests for the telelogger protocol detection engine and its BLE
// commands (firmware 5.2.0).
//
// run_tests.sh extracts the two marked blocks ("host-test-extract") from
// Freematics-master/firmware_v5/telelogger/telelogger.ino and compiles them
// here, unchanged, against:
//  - the real FreematicsOBD.cpp (COBD::init / detectProtocol),
//  - the simulated co-processor of fake_coprocessor.h (virtual time),
//  - small stand-ins for the telelogger globals (state, NVS, Serial, sys,
//    battery voltage, processBLE).
// These are SIMULATION tests of the scheduling/reporting logic; they do not
// replace tests on the device and vehicle (see TEST_REPORT.md).
#include <Arduino.h>
#include <cstdarg>
#include <functional>
#include <map>
#include <string>
#include "FreematicsBase.h"
#include "FreematicsOBD.h"
#include "utility/obd_detect.h"
#include "fake_coprocessor.h"
#include "test_harness.h"

// ---------------------------------------------------------------------
// telelogger environment stand-ins (same names and values as telelogger.ino)
// ---------------------------------------------------------------------
#define ENABLE_OBD 1
#define ENABLE_BLE 1
#define STATE_OBD_READY 0x2
#define STATE_WORKING 0x100
#define STATE_STANDBY 0x200
#define HEX 16
#define A0 36

class State {
public:
  bool check(uint16_t flags) { return (m_state & flags) == flags; }
  void set(uint16_t flags) { m_state |= flags; }
  void clear(uint16_t flags) { m_state &= ~flags; }
  uint16_t m_state = 0;
};
State state;

static bool g_verbose = getenv("DET_VERBOSE") != nullptr;
struct HostSerial {
  void print(const char* s) { if (g_verbose) fputs(s, stdout); }
  void print(int v, int base = 10) { if (g_verbose) printf(base == 16 ? "%X" : "%d", v); }
  void println(const char* s = "") { if (g_verbose) puts(s); }
  void println(int v, int base = 10) { if (g_verbose) printf(base == 16 ? "%X\n" : "%d\n", v); }
  int printf(const char* fmt, ...) {
    if (!g_verbose) return 0;
    va_list ap;
    va_start(ap, fmt);
    int n = vprintf(fmt, ap);
    va_end(ap);
    return n;
  }
} Serial;

typedef int esp_err_t;
typedef uint32_t nvs_handle_t;
#define ESP_OK 0
#define ESP_ERR_NVS_NOT_FOUND 0x1102
static std::map<std::string, uint8_t> g_nvs;
static bool g_nvsFail = false;
nvs_handle_t nvs = 1;
esp_err_t nvs_get_u8(nvs_handle_t, const char* key, uint8_t* value)
{
  auto it = g_nvs.find(key);
  if (it == g_nvs.end()) return ESP_ERR_NVS_NOT_FOUND;
  *value = it->second;
  return ESP_OK;
}
esp_err_t nvs_set_u8(nvs_handle_t, const char* key, uint8_t value)
{
  if (g_nvsFail) return 1;
  g_nvs[key] = value;
  return ESP_OK;
}
esp_err_t nvs_erase_key(nvs_handle_t, const char* key)
{
  return g_nvs.erase(key) ? ESP_OK : ESP_ERR_NVS_NOT_FOUND;
}
esp_err_t nvs_commit(nvs_handle_t) { return g_nvsFail ? 1 : ESP_OK; }

static int g_adc = 1128;   // 1128 * 45 / 4095 = 12.40 V
int analogRead(int) { return g_adc; }
struct { uint8_t devType = 14; } sys;   // > 12: voltage from analogRead(A0)
float batteryVoltage = 12.4f;

// processBLE() stand-in: counts calls and lets a test inject BLE commands
static std::function<void()> g_bleHook;
static int g_bleCalls = 0;
static uint64_t g_lastBle = 0, g_maxBleGap = 0;
void processBLE(int timeout, bool obdSafe)
{
  g_bleCalls++;
  if (g_lastBle && g_now - g_lastBle > g_maxBleGap) g_maxBleGap = g_now - g_lastBle;
  g_lastBle = g_now;
  if (g_bleHook) g_bleHook();
}

class OBD : public COBD
{
protected:
  void idleTasks() override { processBLE(0, false); }
};
OBD obd;

// ---------------------------------------------------------------------
// the code under test, extracted verbatim from telelogger.ino
// ---------------------------------------------------------------------
#include "det_engine.inc"
#include "det_commands.inc"

static const DET_STATUS g_detInitial = det;
static FakeLink* g_link = nullptr;
#define RESP 392   /* BLE_RESP_MAX (400) minus a "#tag12:" prefix */

static void resetEnv(bool keepNvs = false)
{
  delete g_link;
  g_link = new FakeLink();
  g_now = 1000;
  obd = OBD();
  obd.begin(g_link);
  g_link->setIdleCallback(detLinkIdle);
  memset(detLog, 0, sizeof(detLog));
  detLogSeq = 0;
  det = g_detInitial;
  detRequestMode = DET_MODE_NONE;
  detAbortRequested = false;
  obdResetRequested = false;
  state.m_state = STATE_WORKING;
  if (!keepNvs) g_nvs.clear();
  g_nvsFail = false;
  g_adc = 1128;
  batteryVoltage = 12.4f;
  g_bleHook = nullptr;
  g_bleCalls = 0;
  g_lastBle = 0;
  g_maxBleGap = 0;
  detLoadConfig();
}

// what process() does with the result of a round
static int processRound(uint8_t mode)
{
  int proto = detRun(mode);
  if (proto >= 0) state.set(STATE_OBD_READY);
  return proto;
}

static int countEntries(char kind)
{
  int n = 0;
  uint32_t first = detLogSeq > DET_LOG_SIZE ? detLogSeq - DET_LOG_SIZE : 0;
  for (uint32_t i = first; i < detLogSeq; i++) if (detLog[i % DET_LOG_SIZE].kind == kind) n++;
  return n;
}

// =====================================================================

TEST(boot_round_on_can_vehicle_connects_and_remembers_protocol)
{
  resetEnv();
  g_link->vehicle.protocols = {6};
  CHECK_EQ(processRound(DET_MODE_BOOT), 6);
  CHECK_EQ(det.state, DET_OK);
  CHECK_EQ(det.active, 6);
  CHECK(det.activeAuto);
  CHECK_EQ(det.bits, 11);
  CHECK_EQ(det.cached, 6);
  CHECK_EQ(g_nvs["OBD_PLAST"], 6);
  CHECK_EQ(countEntries('A'), 1);
  CHECK_EQ(countEntries('E'), 1);
  // the boot round used the automatic search with "ATSP 0"
  bool atsp0 = false;
  for (auto& c : g_link->sent) if (c == "ATSP 0") atsp0 = true;
  CHECK(atsp0);
}

TEST(next_boot_uses_remembered_protocol_first)
{
  resetEnv();
  g_link->vehicle.protocols = {3};
  g_nvs["OBD_PLAST"] = 3;
  resetEnv(true);
  g_link->vehicle.protocols = {3};
  g_link->coproc.autoIncludesKline = false;   // the automatic search would not find it
  CHECK_EQ(det.cached, 3);
  CHECK_EQ(processRound(DET_MODE_BOOT), 3);
  CHECK_EQ(det.attempts, 1);
  CHECK_EQ(det.activeAuto, 0);
  bool atsp3 = false;
  for (auto& c : g_link->sent) if (c == "ATSP 3") atsp3 = true;
  CHECK(atsp3);
}

TEST(invalid_stored_values_are_ignored)
{
  resetEnv();
  g_nvs["OBD_PSEL"] = 1;      // J1850: not supported
  g_nvs["OBD_PLAST"] = 0x10;  // KW1281: experimental, never cached
  resetEnv(true);
  CHECK_EQ(det.selected, PROTO_AUTO);
  CHECK_EQ(det.cached, PROTO_AUTO);
}

TEST(golf_like_kline_car_found_by_first_full_round)
{
  // ISO 9141-2 car, co-processor automatic search does not reach it
  resetEnv();
  g_link->vehicle.protocols = {3};
  g_link->coproc.autoIncludesKline = false;
  CHECK_EQ(processRound(DET_MODE_BOOT), -1);
  CHECK_EQ(det.state, DET_FAILED);
  CHECK_EQ(detDue(), DET_MODE_NONE);          // retry interval not over
  g_now += DET_RETRY_INTERVAL;
  uint8_t mode = detDue();
  CHECK_EQ(mode, DET_MODE_FULL);              // first retry is a full round
  g_lastBle = 0;
  g_maxBleGap = 0;
  CHECK_EQ(processRound(mode), 3);
  CHECK_EQ(det.cached, 3);
  CHECK_EQ(g_nvs["OBD_PLAST"], 3);
  CHECK(state.check(STATE_OBD_READY));
  // BLE stayed serviced during the ~25 s of K-Line attempts
  printf("    BLE serviced %d times, longest gap %llu ms\n", g_bleCalls, (unsigned long long)g_maxBleGap);
  CHECK(g_bleCalls > 100);
  CHECK(g_maxBleGap <= 600);
}

TEST(schedule_short_rounds_and_full_round_backoff)
{
  resetEnv();   // ignition off: nothing answers
  CHECK_EQ(processRound(DET_MODE_BOOT), -1);
  g_now += DET_RETRY_INTERVAL;
  CHECK_EQ(detDue(), DET_MODE_FULL);
  uint64_t t0 = g_now;
  CHECK_EQ(processRound(DET_MODE_FULL), -1);
  printf("    ignition-off full round: %llu ms\n", (unsigned long long)(g_now - t0));
  CHECK_EQ(det.fullBackoff, 60000);
  CHECK_EQ(detDue(), DET_MODE_NONE);
  g_now += DET_RETRY_INTERVAL;
  CHECK_EQ(detDue(), DET_MODE_SHORT);
  t0 = g_now;
  CHECK_EQ(processRound(DET_MODE_SHORT), -1);
  CHECK_EQ(det.count, 1);                     // a single automatic-search attempt
  CHECK(g_now - t0 < 20000);
  g_now += 60000;
  CHECK_EQ(detDue(), DET_MODE_FULL);          // back-off elapsed
  processRound(DET_MODE_FULL);
  CHECK_EQ(det.fullBackoff, 120000);
  CHECK_EQ(det.failedRounds, 4);
  for (int i = 0; i < 4; i++) {
    g_now += 400000;
    processRound(DET_MODE_FULL);
  }
  CHECK_EQ(det.fullBackoff, DET_FULL_BACKOFF_MAX);
}

TEST(engine_start_triggers_round_at_once)
{
  resetEnv();
  CHECK_EQ(processRound(DET_MODE_BOOT), -1);
  CHECK(det.lastVoltage > 12.0f && det.lastVoltage < 12.8f);
  CHECK_EQ(detDue(), DET_MODE_NONE);
  batteryVoltage = 14.1f;                     // alternator charging
  CHECK_EQ(detDue(), DET_MODE_IGNITION);
  g_link->vehicle.protocols = {6};
  g_adc = 1290;
  CHECK_EQ(processRound(DET_MODE_IGNITION), 6);
  // no repeated trigger at the same voltage
  state.clear(STATE_OBD_READY);
  CHECK_EQ(detDue(), DET_MODE_NONE);
}

TEST(manual_selection_validation_and_persistence)
{
  resetEnv();
  char out[RESP];
  detSelect("1", out, RESP);
  CHECK_STR(out, "ERR:UNSUPPORTED");          // J1850 PWM: no transceiver
  detSelect("2", out, RESP);
  CHECK_STR(out, "ERR:UNSUPPORTED");          // J1850 VPW
  detSelect("B", out, RESP);
  CHECK_STR(out, "ERR:UNSUPPORTED");          // J1939 is not a diagnostic protocol here
  detSelect("XYZ", out, RESP);
  CHECK_STR(out, "ERR:FORMAT");
  detSelect("3", out, RESP);
  CHECK_EQ(strcmp(out, "OK"), 0);
  CHECK_EQ(det.selected, 3);
  CHECK_EQ(g_nvs["OBD_PSEL"], 3);
  CHECK_EQ(detRequestMode, DET_MODE_USER);
  detSelect("10", out, RESP);                 // KW1281: manual, experimental
  CHECK_EQ(strcmp(out, "OK"), 0);
  detSelect("AUTO", out, RESP);
  CHECK_EQ(det.selected, PROTO_AUTO);
  CHECK_EQ(g_nvs["OBD_PSEL"], 0);
  g_nvsFail = true;
  detSelect("6", out, RESP);
  CHECK_EQ(strcmp(out, "OK:VOLATILE"), 0);
  CHECK_EQ(det.selected, 6);
}

TEST(manual_selection_rounds_try_only_that_protocol)
{
  resetEnv();
  g_nvs["OBD_PSEL"] = 4;
  resetEnv(true);
  g_link->vehicle.protocols = {6};            // wrong protocol selected
  CHECK_EQ(processRound(DET_MODE_BOOT), -1);
  CHECK_EQ(det.count, 1);
  bool otherTried = false;
  for (auto& c : g_link->sent) if (c.rfind("ATSP", 0) == 0 && c != "ATSP 4") otherTried = true;
  CHECK(!otherTried);
  g_now += DET_RETRY_INTERVAL;
  CHECK_EQ(detDue(), DET_MODE_MANUAL);
  g_link->vehicle.protocols = {4};
  CHECK_EQ(processRound(DET_MODE_MANUAL), 4);
}

TEST(selection_change_aborts_running_round_and_restarts)
{
  resetEnv();
  g_link->vehicle.protocols = {4};
  g_link->coproc.autoIncludesKline = false;
  bool sent = false;
  char out[RESP];
  g_bleHook = [&]() {
    if (!sent && det.state == DET_RUNNING && det.index >= 2) {
      sent = true;
      detSelect("4", out, RESP);   // user picks KWP 5-baud while CAN is being tried
    }
  };
  CHECK_EQ(processRound(DET_MODE_FULL), -1);
  CHECK(sent);
  CHECK_EQ(det.state, DET_ABORTED);
  CHECK(det.attempts < 5);
  CHECK_EQ(det.failedRounds, 0);              // an aborted round is not a failure
  g_bleHook = nullptr;
  uint8_t mode = detDue();
  CHECK_EQ(mode, DET_MODE_USER);
  CHECK_EQ(processRound(mode), 4);
  CHECK_EQ(det.attempts, 1);
}

TEST(device_off_command_aborts_round)
{
  resetEnv();
  g_link->vehicle.protocols = {3};
  g_link->coproc.autoIncludesKline = false;
  g_bleHook = [&]() { if (det.index >= 1) state.set(STATE_STANDBY); };
  CHECK_EQ(processRound(DET_MODE_FULL), -1);
  CHECK_EQ(det.state, DET_ABORTED);
  char out[RESP];
  detRequest(false, out, RESP);
  CHECK_EQ(strcmp(out, "ERR:STANDBY"), 0);
}

TEST(recovery_same_protocol_then_automatic_search)
{
  resetEnv();
  g_link->vehicle.protocols = {7};
  CHECK_EQ(processRound(DET_MODE_FULL), 7);
  // the vehicle now answers on another protocol (e.g. device moved)
  g_link->vehicle.protocols = {6};
  g_link->sent.clear();
  CHECK(detRecoverSession());
  CHECK_EQ(det.active, 6);
  CHECK_EQ(det.mode, DET_MODE_RECOVER);
  // "ATSP 7" (recover) came before "ATSP 0" (automatic search)
  int i7 = -1, i0 = -1;
  for (int i = 0; i < (int)g_link->sent.size(); i++) {
    if (g_link->sent[i] == "ATSP 7" && i7 < 0) i7 = i;
    if (g_link->sent[i] == "ATSP 0" && i0 < 0) i0 = i;
  }
  CHECK(i7 >= 0 && i0 > i7);
}

TEST(recovery_fails_when_ignition_off)
{
  resetEnv();
  g_link->vehicle.protocols = {6};
  CHECK_EQ(processRound(DET_MODE_BOOT), 6);
  g_link->vehicle.protocols = {};
  uint64_t t0 = g_now;
  CHECK(!detRecoverSession());
  printf("    recovery with ignition off: %llu ms\n", (unsigned long long)(g_now - t0));
  CHECK(g_now - t0 < 25000);
  CHECK_EQ(det.active, -1);
  CHECK_EQ(det.cached, 6);                    // the remembered protocol is kept
}

TEST(recovery_with_manual_selection_keeps_it)
{
  resetEnv();
  g_nvs["OBD_PSEL"] = 5;
  resetEnv(true);
  g_link->vehicle.protocols = {5};
  CHECK_EQ(processRound(DET_MODE_BOOT), 5);
  g_link->sent.clear();
  CHECK(detRecoverSession());
  for (auto& c : g_link->sent) CHECK(c != "ATSP 0");
}

TEST(reset_and_detect_commands)
{
  resetEnv();
  char out[RESP];
  g_link->vehicle.protocols = {6};
  processRound(DET_MODE_BOOT);
  detRequest(false, out, RESP);
  CHECK_EQ(strcmp(out, "OK:CONNECTED"), 0);
  CHECK(!obdResetRequested);
  detRequest(true, out, RESP);
  CHECK_EQ(strcmp(out, "OK"), 0);
  CHECK(obdResetRequested);
  // process(): reset request
  obdResetRequested = false;
  g_link->sent.clear();
  detResetSession();
  CHECK(!state.check(STATE_OBD_READY));
  CHECK_EQ(det.active, -1);
  CHECK_EQ(g_link->sent.size(), 1u);
  CHECK(g_link->sent[0] == "ATPC");
  CHECK_EQ(detDue(), DET_MODE_USER_FULL);
  // not connected, idle: DETECT queues a round
  detRequest(false, out, RESP);
  CHECK_EQ(strcmp(out, "OK"), 0);
  CHECK_EQ(detDue(), DET_MODE_USER);
}

TEST(clear_and_hint_commands)
{
  resetEnv();
  char out[RESP];
  g_nvs["OBD_PSEL"] = 3;
  g_nvs["OBD_PLAST"] = 3;
  resetEnv(true);
  detClear(out, RESP);
  CHECK_EQ(strcmp(out, "OK"), 0);
  CHECK(g_nvs.empty());
  CHECK_EQ(det.selected, PROTO_AUTO);
  CHECK_EQ(det.cached, PROTO_AUTO);
  detHint("10", out, RESP);
  CHECK_STR(out, "ERR:UNSUPPORTED");          // experimental protocols are never auto-used
  detHint("5", out, RESP);
  CHECK_EQ(strcmp(out, "OK"), 0);
  g_link->vehicle.protocols = {5};
  g_link->coproc.autoIncludesKline = false;
  CHECK_EQ(processRound(DET_MODE_BOOT), 5);   // the hint is tried first
  CHECK_EQ(det.attempts, 1);
}

TEST(det_status_reply)
{
  resetEnv();
  char out[RESP];
  int n = detStatus(out, RESP);
  CHECK(n > 0 && n < RESP);
  CHECK_STR(out, "DET=IDLE;");
  CHECK_STR(out, ";ECU=0;");
  CHECK_STR(out, ";PID00=-;");
  g_link->vehicle.protocols = {6};
  processRound(DET_MODE_BOOT);
  n = detStatus(out, RESP);
  printf("    %s\n", out);
  CHECK(n < RESP);
  CHECK_STR(out, "DET=OK;MODE=BOOT;ROUND=1;");
  CHECK_STR(out, ";ECU=1;ACTIVE=6;AUTO=1;BITS=11;SEL=AUTO;CACHED=6;");
  CHECK_STR(out, ";LAST=OK;");
  CHECK_STR(out, ";PID00=BE1FB810;");
  CHECK_STR(out, ";DESC=AUTO ISO 15765-4 (CAN 11/500)");
  CHECK(!strchr(out, '\r') && !strchr(out, '\n'));
  // while running
  std::string seen;
  g_bleHook = [&]() {
    if (seen.empty() && det.state == DET_RUNNING) {
      char b[RESP];
      detStatus(b, RESP);
      seen = b;
    }
  };
  state.clear(STATE_OBD_READY);
  g_link->vehicle.protocols = {};
  processRound(DET_MODE_FULL);
  CHECK_STR(seen.c_str(), "DET=RUNNING;MODE=FULL;");
  CHECK_STR(seen.c_str(), ";STEP=1;STEPS=8;TRY=6;PASS=CACHED;");
}

TEST(protos_reply_lists_only_supported_protocols)
{
  char out[RESP];
  int n = detProtocols(out, RESP);
  printf("    %s (%d bytes)\n", out, n);
  CHECK(n < RESP);
  CHECK_STR(out, "PROTOS=0:AUTO:-:0:AUTO:M,");
  CHECK_STR(out, ",6:CAN11_500:CAN:500000:CAN:AM,");
  CHECK_STR(out, ",9:CAN11_250:CAN:250000:CAN:AM,");
  CHECK_STR(out, ",3:ISO9141:K:10400:5BAUD:AM,");
  CHECK_STR(out, ",10:KW1281:K:0:5BAUD@01:MX;");
  CHECK_STR(out, ";NOTSUP=J1850_PWM,J1850_VPW");
  CHECK(!strstr(out, ",1:") && !strstr(out, ",2:"));
}

TEST(detlog_pages_cover_the_whole_ring_buffer)
{
  resetEnv();
  for (int i = 0; i < 3; i++) {   // ignition off: 3 full rounds wrap the 24-entry ring
    g_now += 400000;
    processRound(DET_MODE_FULL);
  }
  CHECK(detLogSeq > DET_LOG_SIZE);
  char out[RESP];
  uint32_t first = detLogSeq - DET_LOG_SIZE;
  uint32_t expect = first;
  int pages = 0, entries = 0;
  char arg[16] = "";
  for (;;) {
    int n = detLogDump(arg, out, RESP);
    pages++;
    CHECK(n > 0 && n <= RESP - 2);
    CHECK_EQ(strncmp(out, "DETLOG=", 7), 0);
    unsigned long a, b, next;
    CHECK_EQ(sscanf(out, "DETLOG=%lu-%lu;NEXT=%lu", &a, &b, &next), 3);
    CHECK_EQ(a, first);
    CHECK_EQ(b, detLogSeq);
    for (char* p = strchr(out, '\n'); p; p = strchr(p + 1, '\n')) {
      unsigned long seq;
      CHECK_EQ(sscanf(p + 1, "#%lu,", &seq), 1);
      CHECK_EQ(seq, expect);
      expect++;
      entries++;
    }
    if (next >= b || pages > 30) break;
    snprintf(arg, sizeof(arg), "%lu", next);
  }
  printf("    %d entries in %d pages\n", entries, pages);
  CHECK_EQ(entries, DET_LOG_SIZE);
  CHECK_EQ(expect, detLogSeq);
  detLogDump("abc", out, RESP);
  CHECK_EQ(strcmp(out, "ERR:FORMAT"), 0);
  // an attempt line carries all logged fields
  resetEnv();
  g_link->vehicle.protocols = {6};
  processRound(DET_MODE_BOOT);
  detLogDump("", out, RESP);
  printf("    %s\n", out);
  CHECK_STR(out, "\n#0,T=1000,R=1,K=A,P=0,PS=AUTO,Q=0100,RES=OK,PR=1,RT=");
  CHECK_STR(out, ",X=1/0,RX=41 00 BE 1F B8 10");
  CHECK_STR(out, "\n#1,T=1000,R=1,K=E,P=6,M=BOOT,RES=OK,N=1,D=");
  CHECK_STR(out, ",V=12.4,RX=AUTO ISO 15765-4 (CAN 11/");
}

TEST(protocol_from_description_is_numbering_independent)
{
  CHECK_EQ(detProtocolFromDescription("AUTO, ISO 15765-4 (CAN 11/500)"), PROTO_ISO15765_11B_500K);
  CHECK_EQ(detProtocolFromDescription("ISO 15765-4 (CAN 29/500)"), PROTO_ISO15765_29B_500K);
  CHECK_EQ(detProtocolFromDescription("ISO 15765-4 (CAN 11/250)"), PROTO_ISO15765_11B_250K);
  CHECK_EQ(detProtocolFromDescription("ISO 15765-4 (CAN 29/250)"), PROTO_ISO15765_29B_250K);
  CHECK_EQ(detProtocolFromDescription("ISO 9141-2"), PROTO_ISO_9141_2);
  CHECK_EQ(detProtocolFromDescription("ISO 14230-4 (KWP FAST)"), PROTO_KWP2000_FAST);
  CHECK_EQ(detProtocolFromDescription("ISO 14230-4 (KWP 5BAUD)"), PROTO_KWP2000_5KBPS);
  CHECK_EQ(detProtocolFromDescription("AUTO"), -1);
  CHECK_EQ(detProtocolFromDescription(""), -1);
}

TEST(co_processor_not_answering)
{
  resetEnv();
  struct DeadLink : public CLink {
    int sendCommand(const char*, char* buf, int, unsigned int t) override { delay(t); buf[0] = 0; return 0; }
    int receive(char* buf, int, unsigned int t) override { delay(t); buf[0] = 0; return 0; }
    bool send(const char*) override { return true; }
  } dead;
  obd.begin(&dead);
  uint64_t t0 = g_now;
  CHECK_EQ(processRound(DET_MODE_FULL), -1);
  CHECK_EQ(det.lastResult, OBD_INIT_NO_ADAPTER);
  CHECK_EQ(det.attempts, 1);                  // no point trying other protocols
  CHECK(g_now - t0 < 15000);
  char out[RESP];
  detStatus(out, RESP);
  CHECK_STR(out, ";LAST=NO_ADAPTER;");
  obd.begin(g_link);
}

TEST_MAIN()
