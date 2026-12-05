#ifndef FREEMATICS_OBD_DEFS_H
#define FREEMATICS_OBD_DEFS_H

#include <stdint.h>

// Mode 1 PIDs
#define PID_ENGINE_LOAD 0x04
#define PID_COOLANT_TEMP 0x05
#define PID_SHORT_TERM_FUEL_TRIM_1 0x06
#define PID_LONG_TERM_FUEL_TRIM_1 0x07
#define PID_SHORT_TERM_FUEL_TRIM_2 0x08
#define PID_LONG_TERM_FUEL_TRIM_2 0x09
#define PID_FUEL_PRESSURE 0x0A
#define PID_INTAKE_MAP 0x0B
#define PID_RPM 0x0C
#define PID_SPEED 0x0D
#define PID_TIMING_ADVANCE 0x0E
#define PID_INTAKE_TEMP 0x0F
#define PID_MAF_FLOW 0x10
#define PID_THROTTLE 0x11
#define PID_AUX_INPUT 0x1E
#define PID_RUNTIME 0x1F
#define PID_DISTANCE_WITH_MIL 0x21
#define PID_COMMANDED_EGR 0x2C
#define PID_EGR_ERROR 0x2D
#define PID_COMMANDED_EVAPORATIVE_PURGE 0x2E
#define PID_FUEL_LEVEL 0x2F
#define PID_WARMS_UPS 0x30
#define PID_DISTANCE 0x31
#define PID_EVAP_SYS_VAPOR_PRESSURE 0x32
#define PID_BAROMETRIC 0x33
#define PID_CATALYST_TEMP_B1S1 0x3C
#define PID_CATALYST_TEMP_B2S1 0x3D
#define PID_CATALYST_TEMP_B1S2 0x3E
#define PID_CATALYST_TEMP_B2S2 0x3F
#define PID_CONTROL_MODULE_VOLTAGE 0x42
#define PID_ABSOLUTE_ENGINE_LOAD 0x43
#define PID_AIR_FUEL_EQUIV_RATIO 0x44
#define PID_RELATIVE_THROTTLE_POS 0x45
#define PID_AMBIENT_TEMP 0x46
#define PID_ABSOLUTE_THROTTLE_POS_B 0x47
#define PID_ABSOLUTE_THROTTLE_POS_C 0x48
#define PID_ACC_PEDAL_POS_D 0x49
#define PID_ACC_PEDAL_POS_E 0x4A
#define PID_ACC_PEDAL_POS_F 0x4B
#define PID_COMMANDED_THROTTLE_ACTUATOR 0x4C
#define PID_TIME_WITH_MIL 0x4D
#define PID_TIME_SINCE_CODES_CLEARED 0x4E
#define PID_ETHANOL_FUEL 0x52
#define PID_FUEL_RAIL_PRESSURE 0x59
#define PID_HYBRID_BATTERY_PERCENTAGE 0x5B
#define PID_ENGINE_OIL_TEMP 0x5C
#define PID_FUEL_INJECTION_TIMING 0x5D
#define PID_ENGINE_FUEL_RATE 0x5E
#define PID_ENGINE_TORQUE_DEMANDED 0x61
#define PID_ENGINE_TORQUE_PERCENTAGE 0x62
#define PID_ENGINE_REF_TORQUE 0x63
#define PID_ODOMETER 0xA6

typedef enum {
    PROTO_AUTO = 0x0,
    PROTO_ISO_9141_2 = 0x3,
    PROTO_KWP2000_5KBPS = 0x4,
    PROTO_KWP2000_FAST = 0x5,
    PROTO_ISO15765_11B_500K = 0x6,
    PROTO_ISO15765_29B_500K = 0x7,
    PROTO_ISO15765_29B_250K = 0x8,
    PROTO_ISO15765_11B_250K = 0x9,
    PROTO_J1939 = 0xB,
    PROTO_ISO11898_11B_500K = 0xC,
    PROTO_ISO11898_29B_500K = 0xD,
    PROTO_ISO11898_11B_250K = 0xE,
    PROTO_ISO11898_29B_250K = 0xF,
    PROTO_VAG_KW1281 = 0x10
} OBD_PROTOCOLS;

// states
typedef enum {
    OBD_DISCONNECTED = 0,
    OBD_CONNECTING = 1,
    OBD_CONNECTED = 2,
    OBD_FAILED = 3
} OBD_STATES;

/*
 * Protocol detection support (added in telelogger 5.2.0, see
 * FIRMWARE_MODIFICATIONS.md). Everything below is additive: existing code
 * that only uses COBD::init(protocol, quick) is unaffected.
 */

// Result of the last COBD::init() call (COBD::lastInit.result).
typedef enum {
    OBD_INIT_OK = 0,
    OBD_INIT_NO_LINK = 1,        // no co-processor link object
    OBD_INIT_NO_ADAPTER = 2,     // co-processor did not answer ATZ
    OBD_INIT_PROTO_REJECTED = 3, // "ATSP n" not accepted: protocol unsupported by the co-processor
    OBD_INIT_TIMEOUT = 4,        // no complete reply within the probe timeout
    OBD_INIT_NO_DATA = 5,        // "NO DATA": bus initialised but no ECU answered the probe
    OBD_INIT_UNABLE = 6,         // "UNABLE TO CONNECT": co-processor found no ECU
    OBD_INIT_BUS_INIT = 7,       // "BUS INIT: ...ERROR": K-Line 5-baud/fast init failed
    OBD_INIT_BUS_ERROR = 8,      // "CAN ERROR", "BUS ERROR", "FB ERROR", "BUS BUSY", other "ERROR"
    OBD_INIT_DATA_ERROR = 9,     // "DATA ERROR", "<DATA ERROR", "<RX ERROR": checksum/format error
    OBD_INIT_INVALID = 10,       // a reply arrived but it is not a valid positive response
    OBD_INIT_STOPPED = 11,       // "STOPPED": activity interrupted
    OBD_INIT_REJECTED_CMD = 12   // "?": command not understood by the co-processor
} OBD_INIT_RESULT;

// Optional per-call parameters for COBD::init(). Passing no options keeps the
// original behaviour (010D probe, 1000 ms, 1 or 2 probes).
typedef struct {
    uint16_t probeTimeout;          // ms to wait for the probe reply (0 = OBD_TIMEOUT_SHORT)
    uint8_t probeAttempts;          // probes before giving up (0 = quick ? 1 : 2)
    uint16_t retryDelay;            // idle time (ms) before a repeated probe (bus recovery)
    uint8_t probe0100;              // 1 = validate with "0100" (mandatory PID), 0 = legacy "010D"
    const char* const* extraCmds;   // adapter AT commands sent after ATSP (never ECU requests)
    uint8_t extraCount;
    uint16_t retryMask;             // bit n set: result n justifies another probe (0 = always retry)
} OBD_INIT_OPTIONS;


// Outcome of the last COBD::init() call, for logging and reporting.
typedef struct {
    uint8_t protocol;       // protocol requested (OBD_PROTOCOLS)
    uint8_t result;         // OBD_INIT_RESULT
    uint8_t probes;         // probe requests sent
    uint8_t extraAccepted;  // bit n: extraCmds[n] answered "OK"
    uint8_t extraRejected;  // bit n: extraCmds[n] not answered "OK" (e.g. "?")
    uint16_t responseMs;    // time from the last probe request to its reply/timeout
    uint32_t durationMs;    // duration of the whole init() call
    char reply[40];         // printable excerpt of the last relevant reply
} OBD_INIT_REPORT;

// Detection round building blocks (COBD::detectProtocol, utility/obd_detect.h)
#define OBD_PASS_STANDARD 0      // explicit protocol of the automatic sequence
#define OBD_PASS_CACHED 1        // last protocol that worked on this device
#define OBD_PASS_KLINE_COMPAT 2  // K-Line retry with keyword check off / longer ECU timeout
#define OBD_PASS_MANUAL 3        // protocol selected by the user
#define OBD_PASS_RECOVER 4       // re-opening the protocol of a lost session
#define OBD_PASS_AUTO 5          // co-processor automatic search (ATSP 0)

typedef struct {
    uint8_t proto;  // OBD_PROTOCOLS
    uint8_t pass;   // OBD_PASS_*
} OBD_DETECT_CANDIDATE;

#define OBD_DETECT_EV_START 1    // attempt about to start (report = 0)
#define OBD_DETECT_EV_END 2      // attempt finished (report = COBD::lastInit)
#define OBD_DETECT_EV_WAIT 3     // recovery wait between attempts (report = 0)

// Called around every detection attempt; return false to abort the round.
typedef bool (*OBD_DETECT_CALLBACK)(void* ctx, uint8_t event, uint8_t index,
    const OBD_DETECT_CANDIDATE* candidate, const OBD_INIT_REPORT* report);

#endif // FREEMATICS_OBD_DEFS_H
