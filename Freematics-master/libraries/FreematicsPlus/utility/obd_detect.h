/*************************************************************************
* OBD-II protocol detection helpers for Freematics ONE+ (telelogger 5.2.0)
*
* Pure functions with no Arduino/ESP-IDF dependency, so they can be unit
* tested on a development host (see firmware_tests/ in the app repository).
*
* - reply classification of ELM327-style co-processor answers
* - validation of positive OBD responses (e.g. "41 00 BE 3E B8 11")
* - printable excerpts of replies for logs / BLE
* - ATDPN parsing
* - protocol descriptor table (timeouts, recovery times, init method)
*
* Protocol numbers follow the Freematics OBD_PROTOCOLS enum (utility/OBD.h).
* NOTE: Freematics defines 0x8 = CAN 29-bit 250k and 0x9 = CAN 11-bit 250k,
* which is the reverse of the ELM327 numbering (8 = 11-bit 250k). The enum
* is used here because it is the co-processor's own API; bit width shown to
* users is taken from the co-processor's ATDP text whenever available.
*************************************************************************/
#ifndef OBD_DETECT_H
#define OBD_DETECT_H

#include <stdint.h>
#include <string.h>
#include <ctype.h>
#include "OBD.h"

// bus types
#define OBD_BUS_AUTO 0
#define OBD_BUS_CAN 1
#define OBD_BUS_KLINE 2

// protocol flags
#define OBD_PF_AUTO_CANDIDATE 0x01 /* tried by the explicit automatic sequence */
#define OBD_PF_MANUAL 0x02         /* may be selected manually */
#define OBD_PF_EXPERIMENTAL 0x04   /* behaviour not documented by the co-processor vendor */
#define OBD_PF_KLINE 0x08          /* uses the K-Line (5-baud/fast init, bus recovery) */

typedef struct {
    uint8_t id;            // value sent with "ATSP %X"
    const char* code;      // stable short code used over BLE and in logs
    const char* label;     // human readable name
    uint8_t bus;           // OBD_BUS_*
    const char* init;      // initialisation method
    uint32_t baud;         // bus bit rate (0 = automatic / ECU defined)
    uint8_t bits;          // CAN identifier length (11/29), 0 otherwise
    uint16_t probeTimeout; // ms to wait for the first answer (includes bus init)
    uint8_t probeAttempts; // probes per attempt
    uint16_t retryDelay;   // ms idle time before a repeated probe
    uint16_t recoveryMs;   // ms idle time after a failed attempt
    uint16_t retryMask;    // results that justify a repeated probe (bit = result)
    uint8_t flags;         // OBD_PF_*
} OBD_PROTOCOL_INFO;

#define OBD_RESULT_BIT(r) ((uint16_t)1 << (r))
// CAN: "NO DATA"/"CAN ERROR"/"UNABLE" are definitive answers for that bit
// rate/ID length, so only silence or corrupted/invalid data is retried.
#define OBD_RETRY_CAN (OBD_RESULT_BIT(OBD_INIT_TIMEOUT) | OBD_RESULT_BIT(OBD_INIT_STOPPED) | \
                       OBD_RESULT_BIT(OBD_INIT_DATA_ERROR) | OBD_RESULT_BIT(OBD_INIT_INVALID))
// K-Line: 5-baud/fast init is timing sensitive; a failed init or an
// unanswered first request after a successful init is retried once.
#define OBD_RETRY_KLINE (OBD_RETRY_CAN | OBD_RESULT_BIT(OBD_INIT_BUS_INIT) | OBD_RESULT_BIT(OBD_INIT_NO_DATA))

/*
 * Timing rationale (ISO 9141-2 / ISO 14230-2):
 * - 5-baud address byte: 10 bits x 200 ms = 2.0 s, + W1 60..300 ms,
 *   W2/W3 <= 20 ms, W4 25..50 ms, + first request/response (P2/P3)
 *   => first answer after ~2.3..3.0 s. 6 s leaves margin for slow ECUs.
 * - Bus idle before a new init: W5 >= 300 ms; after an aborted session some
 *   ECUs wait up to P3max (5 s). 2.5 s recovery is used after K-Line failures.
 * - Fast init: 25 ms low + 25 ms high + StartCommunication (P2 <= 50 ms).
 * - CAN (ISO 15765-4): P2CAN 50 ms; 1.5 s covers slow gateways.
 * - AUTO: the co-processor searches all protocols itself (CAN then K-Line);
 *   12 s covers a full search even when it prints no "SEARCHING..." text
 *   (the link layer additionally extends the wait when it does).
 */
static const OBD_PROTOCOL_INFO OBD_PROTOCOL_TABLE[] = {
    //id                      code         label                                         bus            init        baud    bits probe  n  retry recov  retryMask        flags
    {PROTO_AUTO,              "AUTO",      "Automatic (co-processor search)",            OBD_BUS_AUTO,  "AUTO",     0,      0,  12000, 1, 0,    1500, OBD_RETRY_CAN,   OBD_PF_MANUAL},
    {PROTO_ISO15765_11B_500K, "CAN11_500", "ISO 15765-4 CAN 11-bit 500 kbps",            OBD_BUS_CAN,   "CAN",      500000, 11, 1500,  2, 200,  300,  OBD_RETRY_CAN,   OBD_PF_AUTO_CANDIDATE | OBD_PF_MANUAL},
    {PROTO_ISO15765_29B_500K, "CAN29_500", "ISO 15765-4 CAN 29-bit 500 kbps",            OBD_BUS_CAN,   "CAN",      500000, 29, 1500,  2, 200,  300,  OBD_RETRY_CAN,   OBD_PF_AUTO_CANDIDATE | OBD_PF_MANUAL},
    {PROTO_ISO15765_11B_250K, "CAN11_250", "ISO 15765-4 CAN 11-bit 250 kbps",            OBD_BUS_CAN,   "CAN",      250000, 11, 1500,  2, 200,  300,  OBD_RETRY_CAN,   OBD_PF_AUTO_CANDIDATE | OBD_PF_MANUAL},
    {PROTO_ISO15765_29B_250K, "CAN29_250", "ISO 15765-4 CAN 29-bit 250 kbps",            OBD_BUS_CAN,   "CAN",      250000, 29, 1500,  2, 200,  300,  OBD_RETRY_CAN,   OBD_PF_AUTO_CANDIDATE | OBD_PF_MANUAL},
    {PROTO_KWP2000_FAST,      "KWP_FAST",  "ISO 14230-4 KWP2000 fast init 10.4 kbps",    OBD_BUS_KLINE, "FAST",     10400,  0,  3000,  2, 1000, 1500, OBD_RETRY_KLINE, OBD_PF_AUTO_CANDIDATE | OBD_PF_MANUAL | OBD_PF_KLINE},
    {PROTO_KWP2000_5KBPS,     "KWP_5BAUD", "ISO 14230-4 KWP2000 5-baud init 10.4 kbps",  OBD_BUS_KLINE, "5BAUD",    10400,  0,  6000,  2, 2500, 2500, OBD_RETRY_KLINE, OBD_PF_AUTO_CANDIDATE | OBD_PF_MANUAL | OBD_PF_KLINE},
    {PROTO_ISO_9141_2,        "ISO9141",   "ISO 9141-2 5-baud init 10.4 kbps",           OBD_BUS_KLINE, "5BAUD",    10400,  0,  6000,  2, 2500, 2500, OBD_RETRY_KLINE, OBD_PF_AUTO_CANDIDATE | OBD_PF_MANUAL | OBD_PF_KLINE},
    {PROTO_VAG_KW1281,        "KW1281",    "VAG KW1281 (experimental)",                  OBD_BUS_KLINE, "5BAUD@01", 0,      0,  8000,  2, 3000, 3000, OBD_RETRY_KLINE, OBD_PF_MANUAL | OBD_PF_EXPERIMENTAL | OBD_PF_KLINE},
};
#define OBD_PROTOCOL_COUNT (sizeof(OBD_PROTOCOL_TABLE) / sizeof(OBD_PROTOCOL_TABLE[0]))

static inline const OBD_PROTOCOL_INFO* obdProtocolInfo(uint8_t id)
{
    for (unsigned i = 0; i < OBD_PROTOCOL_COUNT; i++) {
        if (OBD_PROTOCOL_TABLE[i].id == id) return &OBD_PROTOCOL_TABLE[i];
    }
    return 0;
}

static inline const char* obdInitResultName(uint8_t result)
{
    switch (result) {
    case OBD_INIT_OK: return "OK";
    case OBD_INIT_NO_LINK: return "NO_LINK";
    case OBD_INIT_NO_ADAPTER: return "NO_ADAPTER";
    case OBD_INIT_PROTO_REJECTED: return "PROTO_REJECTED";
    case OBD_INIT_TIMEOUT: return "TIMEOUT";
    case OBD_INIT_NO_DATA: return "NO_DATA";
    case OBD_INIT_UNABLE: return "UNABLE";
    case OBD_INIT_BUS_INIT: return "BUS_INIT";
    case OBD_INIT_BUS_ERROR: return "BUS_ERROR";
    case OBD_INIT_DATA_ERROR: return "DATA_ERROR";
    case OBD_INIT_INVALID: return "INVALID";
    case OBD_INIT_STOPPED: return "STOPPED";
    case OBD_INIT_REJECTED_CMD: return "REJECTED_CMD";
    }
    return "UNKNOWN";
}

static inline bool obdContains(const char* s, const char* token)
{
    return s && strstr(s, token) != 0;
}

static inline bool obdIsGap(char c)
{
    return c == ' ' || c == '\r' || c == '\n';
}

/*
 * 5.2.1: like obdContains(), but every space in `words` matches any run of
 * spaces, CR or LF in `s`. The user's ONE+ answered a failed K-Line init
 * with "BUS INIT: ...ERROR" split over several lines (exported log
 * 2026-12-05: "BUS|INIT:|...ERROR"), which strstr("BUS INIT") misses.
 */
static inline bool obdContainsWords(const char* s, const char* words)
{
    if (!s || !words || !*words) return false;
    for (const char* start = s; *start; start++) {
        const char* p = start;
        const char* w = words;
        while (*w) {
            if (*w == ' ') {
                if (!obdIsGap(*p)) break;
                while (obdIsGap(*p)) p++;
                while (*w == ' ') w++;
                continue;
            }
            if (*p != *w) break;
            p++;
            w++;
        }
        if (!*w) return true;
    }
    return false;
}

/*
 * Classify a co-processor reply. Returns OBD_INIT_OK when the reply contains
 * no known error text (the caller must still validate the data itself).
 * Order matters: "BUS INIT: ...ERROR" must not be reported as a generic
 * bus error, "<DATA ERROR" must not be reported as NO_DATA, etc.
 * Multi-word texts are matched across line breaks (obdContainsWords).
 */
static inline uint8_t obdClassifyReply(const char* reply)
{
    if (!reply || !*reply) return OBD_INIT_TIMEOUT;
    if (obdContains(reply, "STOPPED")) return OBD_INIT_STOPPED;
    if (obdContainsWords(reply, "BUS INIT") && obdContains(reply, "ERROR")) return OBD_INIT_BUS_INIT;
    if (obdContains(reply, "UNABLE")) return OBD_INIT_UNABLE;
    if (obdContainsWords(reply, "DATA ERROR") || obdContainsWords(reply, "RX ERROR")) return OBD_INIT_DATA_ERROR;
    if (obdContainsWords(reply, "NO DATA")) return OBD_INIT_NO_DATA;
    if (obdContainsWords(reply, "CAN ERROR") || obdContainsWords(reply, "BUS ERROR") ||
        obdContainsWords(reply, "FB ERROR") || obdContainsWords(reply, "BUS BUSY") ||
        obdContains(reply, "ERROR")) return OBD_INIT_BUS_ERROR;
    if (obdContains(reply, "TIMEOUT")) return OBD_INIT_TIMEOUT;
    // a lone "?" line: command not understood
    const char* p = reply;
    while (*p == '\r' || *p == '\n' || *p == ' ') p++;
    if (*p == '?' && (p[1] == 0 || p[1] == '\r' || p[1] == '\n' || p[1] == '>')) return OBD_INIT_REJECTED_CMD;
    return OBD_INIT_OK;
}

static inline int obdHexNibble(char c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    return -1;
}

/*
 * True when one line of `reply` is a positive response "41 <pid>" (mode 01)
 * followed by at least `minBytes` data bytes. Lines may use spaces or not and
 * may carry an ISO-TP frame index ("0: "). Lines containing anything other
 * than hex digits and spaces (e.g. "SEARCHING...", "BUS INIT: ...OK",
 * "NO DATA", an echoed command) are ignored, which prevents false positives.
 */
static inline bool obdReplyHasPid(const char* reply, uint8_t pid, uint8_t minBytes)
{
    if (!reply) return false;
    const char* line = reply;
    while (*line) {
        const char* end = line;
        while (*end && *end != '\r' && *end != '\n') end++;
        // optional "n:" frame index
        const char* p = line;
        const char* colon = 0;
        for (const char* q = line; q < end; q++) {
            if (*q == ':') { colon = q; break; }
        }
        if (colon && colon - line <= 2) p = colon + 1;
        uint8_t bytes[16];
        int count = 0;
        int nibble = -1;
        bool valid = true;
        for (; p < end; p++) {
            if (*p == ' ') {
                if (nibble >= 0) { valid = false; break; } // odd digit group
                continue;
            }
            int v = obdHexNibble(*p);
            if (v < 0) { valid = false; break; }
            if (nibble < 0) {
                nibble = v;
            } else {
                if (count < (int)sizeof(bytes)) bytes[count] = (uint8_t)((nibble << 4) | v);
                count++;
                nibble = -1;
            }
        }
        if (nibble >= 0) valid = false;
        if (valid && count >= 2 + minBytes && bytes[0] == 0x41 && bytes[1] == pid) return true;
        line = end;
        while (*line == '\r' || *line == '\n') line++;
    }
    return false;
}

/*
 * Printable one-line excerpt of a reply for logs and BLE: line breaks become
 * '|', '>' prompts and non-printable bytes are dropped, characters that are
 * field separators in BLE replies (',' ';' '=') become ' ', spaces collapse.
 * Returns the excerpt length.
 */
static inline int obdExcerpt(const char* in, char* out, int outSize)
{
    int n = 0;
    bool pendingBreak = false;
    if (!out || outSize <= 0) return 0;
    out[0] = 0;
    if (!in) return 0;
    for (const char* p = in; *p && n < outSize - 1; p++) {
        unsigned char c = (unsigned char)*p;
        if (c == '\r' || c == '\n') {
            if (n > 0) pendingBreak = true;
            continue;
        }
        if (c == '>' || c < 0x20 || c > 0x7e) continue;
        if (c == ',' || c == ';' || c == '=') c = ' ';
        if (pendingBreak) {
            if (n > 0 && out[n - 1] == ' ') n--;
            if (n >= outSize - 2) break;
            out[n++] = '|';
            pendingBreak = false;
            if (c == ' ') continue;
        }
        if (c == ' ' && (n == 0 || out[n - 1] == ' ' || out[n - 1] == '|')) continue;
        out[n++] = (char)c;
    }
    while (n > 0 && (out[n - 1] == ' ' || out[n - 1] == '|')) n--;
    out[n] = 0;
    return n;
}

/*
 * Parse an ATDPN reply. ELM-style answers: "6" (protocol 6), "A6" (found by
 * automatic search, now 6), "10" (protocol 0x10). Returns the protocol
 * number or -1. *autoSearch (optional) is set when the "A" prefix is present.
 */
static inline int obdParseDpn(const char* reply, bool* autoSearch)
{
    if (autoSearch) *autoSearch = false;
    if (!reply) return -1;
    const char* line = reply;
    while (*line) {
        while (*line == '\r' || *line == '\n' || *line == ' ' || *line == '>') line++;
        const char* end = line;
        while (*end && *end != '\r' && *end != '\n' && *end != '>') end++;
        int len = (int)(end - line);
        while (len > 0 && line[len - 1] == ' ') len--;
        bool allHex = len > 0 && len <= 3;
        for (int i = 0; allHex && i < len; i++) {
            if (obdHexNibble(line[i]) < 0) allHex = false;
        }
        if (allHex) {
            const char* digits = line;
            int dlen = len;
            if (len == 2 && (line[0] == 'A' || line[0] == 'a')) {
                if (autoSearch) *autoSearch = true;
                digits = line + 1;
                dlen = 1;
            }
            int value = 0;
            for (int i = 0; i < dlen; i++) value = (value << 4) | obdHexNibble(digits[i]);
            return value;
        }
        line = end;
        if (!*line) break;
    }
    return -1;
}

/*
 * CAN identifier length from an ATDP description such as
 * "ISO 15765-4 (CAN 11/500)" or "AUTO, ISO 15765-4 (CAN 29/250)".
 * Returns 11, 29 or 0 when the text does not say.
 */
static inline int obdCanBitsFromDescription(const char* dp)
{
    if (!dp) return 0;
    if (strstr(dp, "11/") || strstr(dp, "11 BIT") || strstr(dp, "11BIT") || strstr(dp, "11-bit")) return 11;
    if (strstr(dp, "29/") || strstr(dp, "29 BIT") || strstr(dp, "29BIT") || strstr(dp, "29-bit")) return 29;
    return 0;
}

/*
 * Preference among failure reasons when summarising a detection round:
 * a reason that proves an ECU or a bus is present (init error, checksum
 * error, invalid data) is more informative than silence.
 */
static inline uint8_t obdResultWeight(uint8_t result)
{
    switch (result) {
    case OBD_INIT_DATA_ERROR: return 9;
    case OBD_INIT_INVALID: return 8;
    case OBD_INIT_BUS_INIT: return 7;
    case OBD_INIT_BUS_ERROR: return 6;
    case OBD_INIT_NO_DATA: return 5;
    case OBD_INIT_STOPPED: return 4;
    case OBD_INIT_UNABLE: return 3;
    case OBD_INIT_TIMEOUT: return 2;
    case OBD_INIT_PROTO_REJECTED: return 1;
    default: return 0;
    }
}

/*
 * True when a failed K-Line attempt shows evidence that something is on the
 * K-Line (so a keyword-tolerant compatibility retry is justified).
 */
static inline bool obdKlineEvidence(uint8_t result)
{
    return result == OBD_INIT_BUS_INIT || result == OBD_INIT_DATA_ERROR || result == OBD_INIT_INVALID;
}

/*
 * Ordered attempt list for one detection round.
 *  - selected != PROTO_AUTO (manual selection): only that protocol.
 *  - automatic, full round: cached protocol first (if any), then the
 *    co-processor's own automatic search (the path used before 5.2.0, so
 *    vehicles that worked keep connecting the same way), then every explicit
 *    protocol of the table in order: CAN 11/500, 29/500, 11/250, 29/250,
 *    KWP2000 fast, KWP2000 5-baud, ISO 9141-2 (cached one skipped).
 *  - automatic, short round (periodic retry): cached protocol, or the
 *    automatic search when nothing is cached. Keeps ECU traffic low while the
 *    ignition is off.
 * Unknown/unsupported protocol numbers are ignored. Returns the count.
 */
static inline int obdBuildCandidates(uint8_t selected, uint8_t cached, bool full,
    OBD_DETECT_CANDIDATE* out, int max)
{
    int n = 0;
    if (!out || max <= 0) return 0;
    if (selected != PROTO_AUTO) {
        const OBD_PROTOCOL_INFO* info = obdProtocolInfo(selected);
        if (info && (info->flags & OBD_PF_MANUAL)) {
            out[n].proto = selected;
            out[n].pass = OBD_PASS_MANUAL;
            n++;
        }
        return n;
    }
    const OBD_PROTOCOL_INFO* cachedInfo = cached != PROTO_AUTO ? obdProtocolInfo(cached) : 0;
    if (cachedInfo && !(cachedInfo->flags & OBD_PF_MANUAL)) cachedInfo = 0;
    if (cachedInfo && (cachedInfo->flags & OBD_PF_EXPERIMENTAL)) cachedInfo = 0; // never auto-use experimental
    if (cachedInfo && n < max) {
        out[n].proto = cached;
        out[n].pass = OBD_PASS_CACHED;
        n++;
    }
    if (!full) {
        if (n == 0 && n < max) {
            out[n].proto = PROTO_AUTO;
            out[n].pass = OBD_PASS_AUTO;
            n++;
        }
        return n;
    }
    if (n < max) {
        out[n].proto = PROTO_AUTO;
        out[n].pass = OBD_PASS_AUTO;
        n++;
    }
    for (unsigned i = 0; i < OBD_PROTOCOL_COUNT && n < max; i++) {
        const OBD_PROTOCOL_INFO* info = &OBD_PROTOCOL_TABLE[i];
        if (!(info->flags & OBD_PF_AUTO_CANDIDATE)) continue;
        if (cachedInfo && info->id == cached) continue;
        out[n].proto = info->id;
        out[n].pass = OBD_PASS_STANDARD;
        n++;
    }
    return n;
}

/*
 * Protocols for the K-Line compatibility pass that follows a round in which
 * a K-Line attempt showed evidence of a K-Line ECU. Manual K-Line selection:
 * that protocol; automatic: KWP2000 5-baud then ISO 9141-2 (both use the
 * 5-baud init where non-standard key bytes are a known incompatibility).
 */
static inline int obdKlineCompatCandidates(uint8_t selected, OBD_DETECT_CANDIDATE* out, int max)
{
    int n = 0;
    if (!out || max <= 0) return 0;
    if (selected != PROTO_AUTO) {
        const OBD_PROTOCOL_INFO* info = obdProtocolInfo(selected);
        if (info && (info->flags & OBD_PF_KLINE) && !(info->flags & OBD_PF_EXPERIMENTAL)) {
            out[n].proto = selected;
            out[n].pass = OBD_PASS_KLINE_COMPAT;
            n++;
        }
        return n;
    }
    const uint8_t order[] = {PROTO_KWP2000_5KBPS, PROTO_ISO_9141_2};
    for (unsigned i = 0; i < sizeof(order) && n < max; i++) {
        out[n].proto = order[i];
        out[n].pass = OBD_PASS_KLINE_COMPAT;
        n++;
    }
    return n;
}

static inline const char* obdPassName(uint8_t pass)
{
    switch (pass) {
    case OBD_PASS_STANDARD: return "STD";
    case OBD_PASS_CACHED: return "CACHED";
    case OBD_PASS_KLINE_COMPAT: return "KCOMPAT";
    case OBD_PASS_MANUAL: return "MANUAL";
    case OBD_PASS_RECOVER: return "RECOVER";
    case OBD_PASS_AUTO: return "AUTO";
    }
    return "?";
}

/*
 * Adapter commands (never sent to an ECU) used for each pass.
 *  - AUTO: "ATSP 0" explicitly selects the co-processor's automatic search,
 *    in case a non-automatic protocol was stored by an earlier ATSP.
 *  - K-Line compatibility: "ATKW0" (do not reject non-standard key bytes)
 *    and "ATST FF" (maximum ECU response timeout). Support for both is
 *    reported per attempt (accepted / rejected bits in the log).
 */
static const char* const OBD_EXTRA_AUTO[] = {"ATSP 0"};
static const char* const OBD_EXTRA_KLINE_COMPAT[] = {"ATKW0", "ATST FF"};

static inline void obdOptionsFor(const OBD_PROTOCOL_INFO* info, uint8_t pass, OBD_INIT_OPTIONS* opts)
{
    memset(opts, 0, sizeof(*opts));
    if (!info) return;
    opts->probeTimeout = info->probeTimeout;
    opts->probeAttempts = info->probeAttempts;
    opts->retryDelay = info->retryDelay;
    opts->retryMask = info->retryMask;
    // KW1281 is not an OBD-II protocol: the vendor sample validates it with
    // the legacy 010D read, so 0100 validation is used for OBD protocols only
    opts->probe0100 = (info->flags & OBD_PF_EXPERIMENTAL) ? 0 : 1;
    if (pass == OBD_PASS_AUTO || info->id == PROTO_AUTO) {
        opts->extraCmds = OBD_EXTRA_AUTO;
        opts->extraCount = sizeof(OBD_EXTRA_AUTO) / sizeof(OBD_EXTRA_AUTO[0]);
    } else if (pass == OBD_PASS_KLINE_COMPAT) {
        opts->extraCmds = OBD_EXTRA_KLINE_COMPAT;
        opts->extraCount = sizeof(OBD_EXTRA_KLINE_COMPAT) / sizeof(OBD_EXTRA_KLINE_COMPAT[0]);
    }
}

#endif // OBD_DETECT_H
