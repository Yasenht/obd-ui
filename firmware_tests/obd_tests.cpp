// Host tests for the FreematicsPlus OBD protocol detection code (5.2.0).
//
// Build and run: firmware_tests/run_tests.sh
//
// Part 1 tests the pure helpers in utility/obd_detect.h.
// Part 2 compiles the real FreematicsOBD.cpp against a simulated co-processor
// (fake_coprocessor.h, virtual time) and checks COBD::init() and
// COBD::detectProtocol(). These are SIMULATION tests: they prove the logic
// under the modelled timing, not the behaviour of real hardware.
#include <Arduino.h>
#include <cstdio>
#include <string>
#include "FreematicsBase.h"
#include "FreematicsOBD.h"
#include "utility/obd_detect.h"
#include "fake_coprocessor.h"

#include "test_harness.h"

// =====================================================================
// Part 1: pure helpers
// =====================================================================

TEST(classify_known_error_texts)
{
    CHECK_EQ(obdClassifyReply("NO DATA\r\r>"), OBD_INIT_NO_DATA);
    CHECK_EQ(obdClassifyReply("BUS INIT: ...ERROR\r"), OBD_INIT_BUS_INIT);
    CHECK_EQ(obdClassifyReply("UNABLE TO CONNECT\r"), OBD_INIT_UNABLE);
    CHECK_EQ(obdClassifyReply("CAN ERROR\r"), OBD_INIT_BUS_ERROR);
    CHECK_EQ(obdClassifyReply("BUS ERROR\r"), OBD_INIT_BUS_ERROR);
    CHECK_EQ(obdClassifyReply("FB ERROR\r"), OBD_INIT_BUS_ERROR);
    CHECK_EQ(obdClassifyReply("BUS BUSY\r"), OBD_INIT_BUS_ERROR);
    CHECK_EQ(obdClassifyReply("<DATA ERROR\r"), OBD_INIT_DATA_ERROR);
    CHECK_EQ(obdClassifyReply("41 00 BE <RX ERROR\r"), OBD_INIT_DATA_ERROR);
    CHECK_EQ(obdClassifyReply("\rSTOPPED\r\r>"), OBD_INIT_STOPPED);
    CHECK_EQ(obdClassifyReply("?\r\r>"), OBD_INIT_REJECTED_CMD);
    CHECK_EQ(obdClassifyReply(""), OBD_INIT_TIMEOUT);
    CHECK_EQ(obdClassifyReply("41 00 BE 3E B8 11\r"), OBD_INIT_OK);
    // "<DATA ERROR" must not be mistaken for "NO DATA"
    CHECK(obdClassifyReply("<DATA ERROR") != OBD_INIT_NO_DATA);
}

// 5.2.1: the user's ONE+ (Golf Mk4 log, 2026-12-05) split the failed K-Line
// init reply over several lines; the log excerpt was "BUS|INIT:|...ERROR".
TEST(classify_texts_split_over_lines)
{
    CHECK_EQ(obdClassifyReply("BUS\rINIT:\r...ERROR\r\r>"), OBD_INIT_BUS_INIT);
    CHECK_EQ(obdClassifyReply("BUS \r\nINIT: \r\n...ERROR\r"), OBD_INIT_BUS_INIT);
    CHECK_EQ(obdClassifyReply("BUS  INIT: ...ERROR"), OBD_INIT_BUS_INIT);
    CHECK_EQ(obdClassifyReply("NO\rDATA\r\r>"), OBD_INIT_NO_DATA);
    CHECK_EQ(obdClassifyReply("<DATA\rERROR\r"), OBD_INIT_DATA_ERROR);
    CHECK_EQ(obdClassifyReply("CAN\rERROR\r"), OBD_INIT_BUS_ERROR);
    // a split "BUS INIT: ...OK" without ERROR is not a failure text
    CHECK_EQ(obdClassifyReply("BUS\rINIT:\r...OK\r"), OBD_INIT_OK);
    // the excerpt of the split reply is exactly what the app showed
    char out[40];
    obdExcerpt("BUS\rINIT:\r...ERROR\r\r>", out, sizeof(out));
    CHECK(std::string(out) == "BUS|INIT:|...ERROR");
}

TEST(contains_words_matching_rules)
{
    CHECK(obdContainsWords("BUS INIT", "BUS INIT"));
    CHECK(obdContainsWords("xxBUS\r\n \rINIT:", "BUS INIT"));
    CHECK(!obdContainsWords("BUSINIT", "BUS INIT"));       // a gap is required
    CHECK(!obdContainsWords("BUS\r", "BUS INIT"));          // incomplete
    CHECK(!obdContainsWords("BUS-INIT", "BUS INIT"));
    CHECK(!obdContainsWords("bus init", "BUS INIT"));       // case-sensitive, as before
    CHECK(!obdContainsWords("", "BUS INIT"));
    CHECK(!obdContainsWords(0, "BUS INIT"));
    CHECK(!obdContainsWords("BUS INIT", ""));
}

TEST(validate_positive_response)
{
    CHECK(obdReplyHasPid("41 00 BE 1F B8 10\r\r", 0x00, 4));
    CHECK(obdReplyHasPid("4100BE1FB810\r", 0x00, 4));                    // no spaces
    CHECK(obdReplyHasPid("SEARCHING...\r41 00 BE 3E B8 11\r", 0x00, 4)); // progress line ignored
    CHECK(obdReplyHasPid("BUS INIT: ...OK\r41 00 BE 1F B8 10\r", 0x00, 4));
    CHECK(obdReplyHasPid("41 00 BE 1F B8 10\r41 00 80 00 00 01\r", 0x00, 4)); // two ECUs
    CHECK(obdReplyHasPid("0: 41 00 BE 3E B8 11\r", 0x00, 4));            // ISO-TP index
    CHECK(obdReplyHasPid("41 0D 00\r", 0x0D, 1));
    // negatives
    CHECK(!obdReplyHasPid("41 00 BE\r", 0x00, 4));          // truncated
    CHECK(!obdReplyHasPid("0100\r", 0x00, 4));              // echoed request
    CHECK(!obdReplyHasPid("NO DATA\r", 0x00, 4));
    CHECK(!obdReplyHasPid("41 0C 1A F8\r", 0x0D, 1));       // other PID
    CHECK(!obdReplyHasPid("7E8 06 41 00 BE 3E B8 11\r", 0x00, 4)); // headers on: not a probe reply format
    CHECK(!obdReplyHasPid("41 00 BE 3E B8 1\r", 0x00, 4));  // odd digit
    CHECK(!obdReplyHasPid("", 0x00, 4));
    CHECK(!obdReplyHasPid(0, 0x00, 4));
}

TEST(excerpt_is_single_line_and_separator_free)
{
    char out[40];
    obdExcerpt("SEARCHING...\r41 00 BE\r\r>", out, sizeof(out));
    CHECK(std::string(out) == "SEARCHING...|41 00 BE");
    obdExcerpt("AUTO, ISO 9141-2\r\r>", out, sizeof(out));
    CHECK(std::string(out) == "AUTO ISO 9141-2");
    obdExcerpt("A=1;B=2", out, sizeof(out));
    CHECK(strchr(out, ';') == 0 && strchr(out, '=') == 0 && strchr(out, ',') == 0);
    char small[8];
    obdExcerpt("BUS INIT: ...ERROR", small, sizeof(small));
    CHECK_EQ(strlen(small), 7);
    obdExcerpt(0, out, sizeof(out));
    CHECK(out[0] == 0);
}

TEST(parse_dpn)
{
    bool aut = false;
    CHECK_EQ(obdParseDpn("A6\r\r>", &aut), 6);
    CHECK(aut);
    CHECK_EQ(obdParseDpn("3\r\r>", &aut), 3);
    CHECK(!aut);
    CHECK_EQ(obdParseDpn("10\r", &aut), 0x10);
    CHECK_EQ(obdParseDpn("OK\rA4\r", &aut), 4);
    CHECK_EQ(obdParseDpn("?\r", &aut), -1);
    CHECK_EQ(obdParseDpn("", &aut), -1);
}

TEST(can_bits_from_description)
{
    CHECK_EQ(obdCanBitsFromDescription("ISO 15765-4 (CAN 11/500)"), 11);
    CHECK_EQ(obdCanBitsFromDescription("AUTO ISO 15765-4 (CAN 29/250)"), 29);
    CHECK_EQ(obdCanBitsFromDescription("ISO 9141-2"), 0);
}

TEST(protocol_table_is_consistent)
{
    std::set<int> ids;
    for (unsigned i = 0; i < OBD_PROTOCOL_COUNT; i++) {
        const OBD_PROTOCOL_INFO& p = OBD_PROTOCOL_TABLE[i];
        CHECK(ids.insert(p.id).second);           // unique
        CHECK(p.probeTimeout >= 1500);            // never the old 1000 ms
        if (p.flags & OBD_PF_KLINE) CHECK(p.recoveryMs >= 300); // ISO W5
        if (p.flags & OBD_PF_EXPERIMENTAL) CHECK(!(p.flags & OBD_PF_AUTO_CANDIDATE));
    }
    // 5-baud: 2.0 s address byte + W1 300 + W2 20 + W3 20 + W4 50 + P2 50 = 2.44 s minimum
    CHECK(obdProtocolInfo(PROTO_ISO_9141_2)->probeTimeout > 2440 * 2);
    CHECK(obdProtocolInfo(PROTO_KWP2000_5KBPS)->probeTimeout > 2440 * 2);
    // J1850 (ELM numbers 1 and 2) is not offered: no transceiver on ONE+
    CHECK(obdProtocolInfo(1) == 0);
    CHECK(obdProtocolInfo(2) == 0);
    CHECK(obdProtocolInfo(PROTO_VAG_KW1281) != 0);
    CHECK(obdProtocolInfo(PROTO_VAG_KW1281)->flags & OBD_PF_EXPERIMENTAL);
}

TEST(candidates_full_round_order)
{
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    CHECK_EQ(n, 8);
    CHECK_EQ(c[0].proto, PROTO_AUTO);
    CHECK_EQ(c[0].pass, OBD_PASS_AUTO);
    const int expected[] = {6, 7, 9, 8, 5, 4, 3};
    for (int i = 0; i < 7; i++) CHECK_EQ(c[i + 1].proto, expected[i]);
}

TEST(candidates_cached_first_and_not_repeated)
{
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, PROTO_ISO_9141_2, true, c, 12);
    CHECK_EQ(n, 8);
    CHECK_EQ(c[0].proto, PROTO_ISO_9141_2);
    CHECK_EQ(c[0].pass, OBD_PASS_CACHED);
    for (int i = 1; i < n; i++) CHECK(c[i].proto != PROTO_ISO_9141_2);
}

TEST(candidates_short_round)
{
    OBD_DETECT_CANDIDATE c[12];
    CHECK_EQ(obdBuildCandidates(PROTO_AUTO, 6, false, c, 12), 1);
    CHECK_EQ(c[0].proto, 6);
    CHECK_EQ(obdBuildCandidates(PROTO_AUTO, 0, false, c, 12), 1);
    CHECK_EQ(c[0].proto, PROTO_AUTO);
    // experimental protocols are never used automatically, even if cached
    CHECK_EQ(obdBuildCandidates(PROTO_AUTO, PROTO_VAG_KW1281, false, c, 12), 1);
    CHECK_EQ(c[0].proto, PROTO_AUTO);
}

TEST(candidates_manual)
{
    OBD_DETECT_CANDIDATE c[12];
    CHECK_EQ(obdBuildCandidates(PROTO_KWP2000_5KBPS, 6, true, c, 12), 1);
    CHECK_EQ(c[0].proto, PROTO_KWP2000_5KBPS);
    CHECK_EQ(c[0].pass, OBD_PASS_MANUAL);
    CHECK_EQ(obdBuildCandidates(PROTO_VAG_KW1281, 0, true, c, 12), 1);
    CHECK_EQ(obdBuildCandidates(1 /* J1850 */, 0, true, c, 12), 0);
    CHECK_EQ(obdBuildCandidates(PROTO_J1939, 0, true, c, 12), 0); // not an OBD-II option
}

TEST(options_for_passes)
{
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_ISO_9141_2), OBD_PASS_STANDARD, &o);
    CHECK_EQ(o.probeTimeout, 6000);
    CHECK_EQ(o.probe0100, 1);
    CHECK_EQ(o.extraCount, 0);
    obdOptionsFor(obdProtocolInfo(PROTO_ISO_9141_2), OBD_PASS_KLINE_COMPAT, &o);
    CHECK_EQ(o.extraCount, 2);
    CHECK(std::string(o.extraCmds[0]) == "ATKW0");
    obdOptionsFor(obdProtocolInfo(PROTO_AUTO), OBD_PASS_AUTO, &o);
    CHECK(std::string(o.extraCmds[0]) == "ATSP 0");
    obdOptionsFor(obdProtocolInfo(PROTO_VAG_KW1281), OBD_PASS_MANUAL, &o);
    CHECK_EQ(o.probe0100, 0); // vendor sample validates KW1281 with 010D
    // every extra command is an adapter (AT) command, never an ECU request
    for (int i = 0; i < 2; i++) CHECK(!strncmp(OBD_EXTRA_KLINE_COMPAT[i], "AT", 2));
}

// =====================================================================
// Part 2: COBD against the simulated co-processor
// =====================================================================

class TestOBD : public COBD {
public:
    int idleCalls = 0;
protected:
    void idleTasks() override { idleCalls++; delay(5); }
};

struct Rig {
    FakeLink link;
    TestOBD obd;
    Rig() { g_now = 1000; obd.begin(&link); }
};

static SimVehicle isoKlineCar()
{
    SimVehicle v;
    v.protocols = {3};
    return v;
}

TEST(legacy_init_fails_on_5baud_kline_without_progress_text)
{
    // reproduces the analysed root cause: 1 s probe vs ~2.6 s 5-baud init
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.coproc.printsProgress = false;
    bool ok = r.obd.init(PROTO_ISO_9141_2);   // original call signature
    CHECK(!ok);
    CHECK(r.obd.lastInit.result == OBD_INIT_STOPPED || r.obd.lastInit.result == OBD_INIT_TIMEOUT);
    CHECK(r.link.stoppedCount >= 1);           // the retry aborted the running init
}

TEST(legacy_init_auto_fails_on_kline_without_progress_text)
{
    Rig r;
    r.link.vehicle = isoKlineCar();
    CHECK(!r.obd.init());
}

TEST(legacy_init_succeeds_when_coproc_prints_progress)
{
    // with "BUS INIT: ..." the link layer extends the wait: works, but only
    // thanks to undocumented co-processor output
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.coproc.printsProgress = true;
    CHECK(r.obd.init(PROTO_ISO_9141_2));
}

TEST(legacy_init_unchanged_for_can_vehicle)
{
    // regression: the original call still connects a CAN vehicle
    Rig r;
    r.link.vehicle.protocols = {6};
    CHECK(r.obd.init());
    CHECK_EQ(r.obd.getState(), OBD_CONNECTED);
    CHECK(r.obd.isValidPID(PID_SPEED));
    Rig q;
    q.link.vehicle.protocols = {6};
    CHECK(q.obd.init(PROTO_AUTO, true));   // telelogger's quick path
}

TEST(new_init_connects_5baud_kline_without_progress_text)
{
    Rig r;
    r.link.vehicle = isoKlineCar();
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_ISO_9141_2), OBD_PASS_STANDARD, &o);
    CHECK(r.obd.init(PROTO_ISO_9141_2, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_OK);
    CHECK_EQ(r.obd.lastInit.probes, 1);
    CHECK(r.obd.lastInit.responseMs >= 2600 && r.obd.lastInit.responseMs < 6000);
    CHECK(std::string(r.obd.lastInit.reply).find("41 00") != std::string::npos);
    CHECK_EQ(r.link.stoppedCount, 0);
}

TEST(stale_reply_is_flushed_before_next_init)
{
    // a legacy attempt with a short timeout leaves the late K-Line reply in
    // the RX buffer (no abort-on-input model); the next init must not read it
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.coproc.abortOnInput = false;
    r.obd.init(PROTO_ISO_9141_2, true);        // times out after 1 s
    g_now += 3000;                             // late reply has arrived
    CHECK(r.link.pendingBytes() > 0);
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_ISO_9141_2), OBD_PASS_STANDARD, &o);
    CHECK(r.obd.init(PROTO_ISO_9141_2, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_OK);
}

TEST(readpid_ignores_late_reply_of_previous_request)
{
    Rig r;
    r.link.vehicle.protocols = {6};
    CHECK(r.obd.init(PROTO_AUTO, true));
    r.link.vehicle.requestMs = 1500;          // one slow answer (> 1 s)
    int v = -1;
    CHECK(!r.obd.readPID(PID_RPM, v));
    r.link.vehicle.requestMs = 45;
    g_now += 1000;                            // late "41 0C" now in the buffer
    CHECK(r.obd.readPID(PID_SPEED, v));       // would previously read 41 0C and fail
    CHECK_EQ(v, 0);
}

TEST(ignition_off_reasons)
{
    Rig r;   // no protocols: ECU silent
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(6), OBD_PASS_STANDARD, &o);
    CHECK(!r.obd.init((OBD_PROTOCOLS)6, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_NO_DATA);
    CHECK_EQ(r.obd.lastInit.probes, 1);        // NO DATA on CAN is not retried
    obdOptionsFor(obdProtocolInfo(PROTO_ISO_9141_2), OBD_PASS_STANDARD, &o);
    CHECK(!r.obd.init(PROTO_ISO_9141_2, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_BUS_INIT);
    CHECK_EQ(r.obd.lastInit.probes, 2);        // K-Line init failure is retried once
    obdOptionsFor(obdProtocolInfo(PROTO_AUTO), OBD_PASS_AUTO, &o);
    CHECK(!r.obd.init(PROTO_AUTO, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_UNABLE);
}

TEST(bus_init_error_recognised_after_progress_text)
{
    Rig r;
    r.link.coproc.printsProgress = true;      // "BUS INIT: ..." then "ERROR"
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_KWP2000_5KBPS), OBD_PASS_STANDARD, &o);
    CHECK(!r.obd.init(PROTO_KWP2000_5KBPS, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_BUS_INIT);
}

TEST(protocol_rejected_by_coprocessor)
{
    Rig r;
    r.link.coproc.accepted = {0, 3, 4, 5, 6, 7, 8, 9};   // no 0x10
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_VAG_KW1281), OBD_PASS_MANUAL, &o);
    CHECK(!r.obd.init(PROTO_VAG_KW1281, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_PROTO_REJECTED);
    CHECK_EQ(r.obd.lastInit.probes, 0);       // nothing sent to the vehicle
}

TEST(invalid_and_checksum_replies)
{
    Rig r;
    r.link.vehicle.protocols = {6};
    r.link.vehicle.garbage = true;
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(6), OBD_PASS_STANDARD, &o);
    CHECK(!r.obd.init((OBD_PROTOCOLS)6, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_INVALID);
    CHECK_EQ(r.obd.lastInit.probes, 2);       // invalid data is retried
    Rig d;
    d.link.vehicle.protocols = {3};
    d.link.vehicle.dataError = true;
    obdOptionsFor(obdProtocolInfo(3), OBD_PASS_STANDARD, &o);
    CHECK(!d.obd.init(PROTO_ISO_9141_2, false, &o));
    CHECK_EQ(d.obd.lastInit.result, OBD_INIT_DATA_ERROR);
}

TEST(extra_commands_accepted_and_rejected_bits)
{
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.coproc.supportsKW0 = false;
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_ISO_9141_2), OBD_PASS_KLINE_COMPAT, &o);
    r.obd.init(PROTO_ISO_9141_2, false, &o);
    CHECK(r.obd.lastInit.extraRejected & 1);  // ATKW0 -> "?"
    CHECK(r.obd.lastInit.extraAccepted & 2);  // ATST FF -> OK
}

struct DetectLog {
    std::vector<std::pair<int, int>> attempts;   // (proto, pass)
    std::vector<int> results;
    int waits = 0;
    int abortAt = -1;
};

static bool detectCb(void* ctx, uint8_t ev, uint8_t index, const OBD_DETECT_CANDIDATE* c, const OBD_INIT_REPORT* rep)
{
    DetectLog* log = (DetectLog*)ctx;
    if (ev == OBD_DETECT_EV_START) {
        if (log->abortAt >= 0 && index >= log->abortAt) return false;
        log->attempts.push_back({c->proto, c->pass});
    } else if (ev == OBD_DETECT_EV_END) {
        log->results.push_back(rep->result);
    } else {
        log->waits++;
    }
    return true;
}

TEST(detect_golf_like_iso9141_when_auto_search_skips_kline)
{
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.coproc.autoIncludesKline = false;  // worst case: co-processor auto search misses it
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    uint8_t err = 0xFF;
    int proto = r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err);
    CHECK_EQ(proto, PROTO_ISO_9141_2);
    CHECK_EQ(err, OBD_INIT_OK);
    CHECK_EQ(log.attempts.back().first, PROTO_ISO_9141_2);
    CHECK_EQ(r.obd.getState(), OBD_CONNECTED);
    CHECK(log.waits >= 1);                      // recovery time between attempts
}

TEST(detect_auto_search_resolves_protocol_number)
{
    Rig r;
    r.link.vehicle.protocols = {7};
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    uint8_t err;
    CHECK_EQ(r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err), 7);
    CHECK_EQ(log.attempts.size(), 1u);          // the auto search found it first time
}

TEST(detect_uses_cached_protocol_first)
{
    Rig r;
    r.link.vehicle.protocols = {4};
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, PROTO_KWP2000_5KBPS, true, c, 12);
    DetectLog log;
    uint8_t err;
    CHECK_EQ(r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err), PROTO_KWP2000_5KBPS);
    CHECK_EQ(log.attempts.size(), 1u);
    CHECK_EQ(log.attempts[0].second, OBD_PASS_CACHED);
}

TEST(detect_kline_compat_pass_for_nonstandard_keywords)
{
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.vehicle.nonStandardKeywords = true;   // init fails unless ATKW0
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    uint8_t err;
    int proto = r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err);
    CHECK_EQ(proto, PROTO_ISO_9141_2);
    CHECK_EQ(log.attempts.back().second, OBD_PASS_KLINE_COMPAT);
}

// 5.2.1 regression: the reply seen on the user's unit with the Golf Mk4
TEST(split_bus_init_reply_is_kline_evidence)
{
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.vehicle.nonStandardKeywords = true;
    r.link.coproc.splitBusInit = true;        // "BUS\rINIT:\r...ERROR"
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_ISO_9141_2), OBD_PASS_STANDARD, &o);
    CHECK(!r.obd.init(PROTO_ISO_9141_2, false, &o));
    CHECK_EQ(r.obd.lastInit.result, OBD_INIT_BUS_INIT);   // 5.2.0: BUS_ERROR
    CHECK(obdKlineEvidence(r.obd.lastInit.result));
    CHECK(std::string(r.obd.lastInit.reply) == "BUS|INIT:|...ERROR");
}

TEST(detect_compat_pass_runs_after_split_bus_init_reply)
{
    // 5.2.0 never reached the compatibility pass with this reply (field log
    // 2026-12-05: 8 attempts per full round, no KCOMPAT entry)
    Rig r;
    r.link.vehicle = isoKlineCar();
    r.link.vehicle.nonStandardKeywords = true;   // init fails unless ATKW0
    r.link.coproc.splitBusInit = true;
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    uint8_t err;
    int proto = r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err);
    CHECK_EQ(proto, PROTO_ISO_9141_2);
    CHECK_EQ(log.attempts.back().second, OBD_PASS_KLINE_COMPAT);
    bool kw0 = false;
    for (auto& s : r.link.sent) if (s == "ATKW0") kw0 = true;
    CHECK(kw0);
}

TEST(detect_split_bus_init_without_ecu_ends_with_reason)
{
    // same reply but nothing ever answers: the compat pass runs once and the
    // round still ends, reporting BUS_INIT rather than a generic bus error
    Rig r;
    r.link.vehicle.protocols = {};               // no ECU on any bus
    r.link.coproc.splitBusInit = true;
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    uint8_t err;
    uint64_t t0 = g_now;
    CHECK_EQ(r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err), -1);
    CHECK(log.attempts.size() <= (size_t)n + 2);
    CHECK_EQ(log.attempts.back().second, OBD_PASS_KLINE_COMPAT);
    uint64_t took = g_now - t0;
    printf("    split-reply full round without ECU: %llu ms, %zu attempts, reason %s\n",
        (unsigned long long)took, log.attempts.size(), obdInitResultName(err));
    CHECK(took < 120000);
}

TEST(detect_ignition_off_is_bounded_and_reports_reason)
{
    Rig r;   // nothing answers
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 6, true, c, 12);
    DetectLog log;
    uint8_t err;
    uint64_t t0 = g_now;
    CHECK_EQ(r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err), -1);
    // finite: every candidate once (+ K-Line compat pass for BUS INIT evidence)
    CHECK(log.attempts.size() <= (size_t)n + 2);
    CHECK(err != OBD_INIT_OK);
    uint64_t took = g_now - t0;
    printf("    ignition-off full round: %llu ms, %zu attempts, reason %s\n",
        (unsigned long long)took, log.attempts.size(), obdInitResultName(err));
    CHECK(took < 120000);
}

TEST(detect_short_ignition_off_round_without_compat_pass)
{
    Rig r;   // nothing answers; periodic rounds disable the compat pass
    r.obd.detectKlineCompat = false;
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    uint8_t err;
    uint64_t t0 = g_now;
    CHECK_EQ(r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err), -1);
    CHECK_EQ(log.attempts.size(), (size_t)n);
    printf("    ignition-off full round without compat pass: %llu ms\n", (unsigned long long)(g_now - t0));
    Rig s;
    n = obdBuildCandidates(PROTO_AUTO, 6, false, c, 12);   // short round
    DetectLog log2;
    t0 = g_now;
    CHECK_EQ(s.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log2, &err), -1);
    CHECK_EQ(log2.attempts.size(), 1u);
    CHECK(g_now - t0 < 5000);
}

TEST(detect_round_can_be_aborted)
{
    Rig r;
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    log.abortAt = 2;
    uint8_t err;
    CHECK_EQ(r.obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err), -1);
    CHECK_EQ(log.attempts.size(), 2u);
}

TEST(detect_manual_wrong_protocol_fails_cleanly)
{
    Rig r;
    r.link.vehicle.protocols = {6};             // CAN car
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_ISO_9141_2, 0, true, c, 12);   // user picked ISO 9141-2
    DetectLog log;
    uint8_t err;
    CHECK_EQ(r.obd.detectProtocol(c, n, PROTO_ISO_9141_2, detectCb, &log, &err), -1);
    CHECK_EQ(err, OBD_INIT_BUS_INIT);
    // only the selected protocol (and its compat retry) were tried: no fallback to CAN
    for (auto& a : log.attempts) CHECK_EQ(a.first, PROTO_ISO_9141_2);
}

TEST(detect_coprocessor_not_answering_aborts_round)
{
    Rig r;
    r.link.coproc.accepted.clear();
    // make ATZ unanswered by simulating a dead link: no protocols and no reply
    class DeadLink : public CLink {
    public:
        int sendCommand(const char*, char* b, int, unsigned int t) override { if (b) b[0] = 0; g_now += t; return 0; }
        int receive(char* b, int, unsigned int t) override { if (b) b[0] = 0; g_now += t; return 0; }
        bool send(const char*) override { return true; }
    } dead;
    TestOBD obd;
    obd.begin(&dead);
    OBD_DETECT_CANDIDATE c[12];
    int n = obdBuildCandidates(PROTO_AUTO, 0, true, c, 12);
    DetectLog log;
    uint8_t err;
    CHECK_EQ(obd.detectProtocol(c, n, PROTO_AUTO, detectCb, &log, &err), -1);
    CHECK_EQ(err, OBD_INIT_NO_ADAPTER);
    CHECK_EQ(log.attempts.size(), 1u);
}

TEST(get_protocol_reports_number_and_description)
{
    Rig r;
    r.link.vehicle.protocols = {9};
    OBD_INIT_OPTIONS o;
    obdOptionsFor(obdProtocolInfo(PROTO_AUTO), OBD_PASS_AUTO, &o);
    CHECK(r.obd.init(PROTO_AUTO, false, &o));
    char desc[40];
    bool aut = false;
    CHECK_EQ(r.obd.getProtocol(desc, sizeof(desc), &aut), 9);
    CHECK(aut);
    CHECK_EQ(obdCanBitsFromDescription(desc), 11);
}

TEST_MAIN()
