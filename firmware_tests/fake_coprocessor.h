// Simulated Freematics OBD co-processor (ELM327-style AT interface) and
// vehicle, with virtual time, for host tests of FreematicsOBD.cpp.
//
// This is a MODEL, not captured hardware behaviour. It reproduces the
// timing facts the analysis relies on (5-baud init duration, abort on new
// input, late replies left in the UART buffer) so the library logic can be
// exercised deterministically. Real co-processor behaviour must still be
// verified on hardware (see TEST_REPORT.md).
#ifndef FAKE_COPROCESSOR_H
#define FAKE_COPROCESSOR_H

#include <Arduino.h>
#include <deque>
#include <map>
#include <set>
#include <string>
#include <vector>
#include "FreematicsBase.h"
#include "utility/obd_detect.h"

extern uint64_t g_now;

struct SimVehicle {
    std::set<int> protocols;          // protocols the engine ECU answers on (empty = ignition off)
    bool nonStandardKeywords = false; // 5-baud key bytes rejected unless ATKW0
    int fiveBaudInitMs = 2600;        // first answer after 5-baud init
    int fastInitMs = 250;             // first answer after fast init
    int canMs = 40;                   // CAN answer delay
    int requestMs = 45;               // answer delay once the session is up
    bool garbage = false;             // answers a truncated "41 00 BE"
    bool dataError = false;           // answers "<DATA ERROR"
    int speed = 0;                    // km/h, below 256
    bool speedAnswers = true;
    std::string clearReply = "44";    // Mode 04; empty = no answer
};

// frame the car broadcasts by itself (door state, lamps...)
struct SimFrame {
    std::string text;                 // line as the co-processor prints it
    int periodMs = 100;
    int firstMs = 10;
};

struct SimCoproc {
    bool supportsMonitor = true;      // ATM1
    bool ignoresMonitorStop = false;  // keeps listening whatever is sent
    bool printsProgress = false;      // "SEARCHING..." / "BUS INIT: ..." text
    // failed K-Line init answered as "BUS\rINIT:\r...ERROR" in one piece, as
    // in the user's exported log (2026-12-05, excerpt "BUS|INIT:|...ERROR")
    bool splitBusInit = false;
    bool abortOnInput = true;         // new input while busy -> "STOPPED"
    std::set<int> accepted = {0, 3, 4, 5, 6, 7, 8, 9}; // ATSP values answered "OK"
    bool supportsKW0 = true;
    std::vector<int> autoOrder = {6, 7, 9, 8, 5, 4, 3}; // internal auto-search order
    bool autoIncludesKline = true;
};

class FakeLink : public CLink {
public:
    SimVehicle vehicle;
    SimCoproc coproc;
    std::vector<std::string> sent;    // every command written (without CR)
    std::vector<SimFrame> bus;        // what ATM1 prints
    int stoppedCount = 0;

    bool send(const char* str) override {
        std::string cmd(str);
        while (!cmd.empty() && (cmd.back() == '\r' || cmd.back() == '\n')) cmd.pop_back();
        sent.push_back(cmd);
        handle(cmd);
        return true;
    }

    int sendCommand(const char* cmd, char* buf, int bufsize, unsigned int timeout) override {
        send(cmd);
        return receive(buf, bufsize, timeout);
    }

    // same algorithm as CLink_UART::receive (prompt detection, "..." handling,
    // idle callback, progress flags), reading from the simulated RX stream
    int receive(char* buffer, int bufsize, unsigned int timeout) override {
        int n = 0;
        unsigned long startTime = millis();
        unsigned long lastIdle = startTime;
        progressSeen = 0;
        if (bufsize > 0) buffer[0] = 0;
        for (;;) {
            unsigned long elapsed = millis() - startTime;
            if (elapsed > timeout) break;
            if (n >= bufsize - 1) break;
            int len = readAvailable(buffer + n, bufsize - n - 1);
            if (len == 0) {
                g_now += 1;
                if (idleCallback && millis() - lastIdle >= 50) {
                    lastIdle = millis();
                    idleCallback();
                }
                continue;
            }
            buffer[n + len] = 0;
            char* prompt = strstr(buffer + (n > 0 ? n - 1 : 0), "\r>");
            if (prompt) {
                n = (int)(prompt - buffer) + 1;
                buffer[n] = 0;
                // anything after the prompt stays in the stream
                break;
            }
            n += len;
            if (strstr(buffer, "...")) {
                if (obdContainsWords(buffer, "BUS INIT")) progressSeen |= LINK_PROGRESS_BUS_INIT;
                else if (strstr(buffer, "SEARCH")) progressSeen |= LINK_PROGRESS_SEARCHING;
                else progressSeen |= LINK_PROGRESS_OTHER;
                buffer[0] = 0;
                n = 0;
                timeout += 30000;
            }
        }
        return n;
    }

    int read() override {
        char c;
        if (readAvailable(&c, 1) == 1) return (unsigned char)c;
        g_now += 1;                   // uart_read_bytes() waits one tick
        return -1;
    }

    void flushInput() override {
        while (!rx.empty() && rx.front().first <= g_now) rx.pop_front();
    }

    size_t pendingBytes() const { return rx.size(); }

private:
    std::deque<std::pair<uint64_t, char>> rx;
    int proto = 0;          // ATSP value (0 = automatic)
    int sessionProto = -1;  // protocol of the established session, -1 = none
    bool sessionAuto = false;
    bool kw0 = false;
    bool monitoring = false;

    int readAvailable(char* out, int max) {
        int n = 0;
        while (n < max && !rx.empty() && rx.front().first <= g_now) {
            out[n++] = rx.front().second;
            rx.pop_front();
        }
        return n;
    }

    void emit(const std::string& text, uint64_t at) {
        // keep the stream ordered in time
        if (!rx.empty() && rx.back().first > at) at = rx.back().first;
        for (char c : text) rx.push_back({at, c});
    }

    bool busy() const { return !rx.empty() && rx.back().first > g_now; }

    static bool isKline(int p) { return p == 3 || p == 4 || p == 5 || p == 0x10; }
    static bool isCan(int p) { return p >= 6 && p <= 9; }

    // time to initialise protocol p and whether the ECU answers on it
    bool tryProtocol(int p, int& ms) {
        bool present = vehicle.protocols.count(p) > 0;
        if (isCan(p)) {
            ms = present ? vehicle.canMs : 300;
            return present;
        }
        if (p == 5) {
            ms = present ? vehicle.fastInitMs : 300;
            return present;
        }
        // 5-baud protocols (3, 4, KW1281)
        ms = vehicle.fiveBaudInitMs;
        if (!present) return false;
        if ((p == 3 || p == 4) && vehicle.nonStandardKeywords && !kw0) return false;
        return true;
    }

    std::string pidReply(int pid) {
        if (vehicle.dataError) return "<DATA ERROR";
        if (pid == 0x00) return vehicle.garbage ? "41 00 BE" : "41 00 BE 1F B8 10";
        if (pid == 0x0D) {
            char b[16];
            snprintf(b, sizeof(b), "41 0D %02X", vehicle.speed);
            return vehicle.speedAnswers ? b : "NO DATA";
        }
        if (pid == 0x0C) return "41 0C 0B 54";
        return "NO DATA";
    }

    void handle(const std::string& cmd) {
        if (coproc.ignoresMonitorStop && monitoring && cmd != "ATZ") return;
        monitoring = false;
        if (busy()) {
            if (coproc.abortOnInput) {
                // ELM-style: any input aborts the running activity
                while (!rx.empty() && rx.back().first > g_now) rx.pop_back();
                emit("\rSTOPPED\r\r>", g_now + 1);
                stoppedCount++;
                if (sessionProto < 0) sessionProto = -1;
                return;
            }
        }
        uint64_t t = std::max<uint64_t>(g_now, rx.empty() ? 0 : rx.back().first);
        if (cmd == "ATM0") {
            emit("OK\r\r>", t + 5);
            return;
        }
        if (cmd == "ATM1" && coproc.supportsMonitor) {
            monitoring = true;
            std::multimap<uint64_t, std::string> lines;
            for (auto& f : bus) {
                for (int at = f.firstMs; at < 8000; at += f.periodMs) lines.insert({t + at, f.text + "\r"});
            }
            for (auto& l : lines) emit(l.second, l.first);
            return;
        }
        if (cmd == "ATZ") {
            rx.clear();
            sessionProto = -1;
            kw0 = false;
            emit("\r\rELM327 v1.4b\r\r>", g_now + 500);
            return;
        }
        if (cmd == "ATE0" || cmd == "ATH0" || cmd == "ATH1" || cmd == "ATPC" || cmd == "ATST FF") {
            emit("OK\r\r>", t + 5);
            return;
        }
        if (cmd.rfind("ATSP ", 0) == 0) {
            int value = (int)strtol(cmd.c_str() + 5, 0, 16);
            if (coproc.accepted.count(value)) {
                proto = value;
                sessionProto = -1;
                emit("OK\r\r>", t + 5);
            } else {
                emit("?\r\r>", t + 5);
            }
            return;
        }
        if (cmd == "ATKW0") {
            if (coproc.supportsKW0) {
                kw0 = true;
                emit("OK\r\r>", t + 5);
            } else {
                emit("?\r\r>", t + 5);
            }
            return;
        }
        if (cmd == "ATDPN") {
            char b[16];
            if (sessionProto < 0) snprintf(b, sizeof(b), "%X\r\r>", proto);
            else snprintf(b, sizeof(b), sessionAuto ? "A%X\r\r>" : "%X\r\r>", sessionProto);
            emit(b, t + 5);
            return;
        }
        if (cmd == "ATDP") {
            int p = sessionProto < 0 ? proto : sessionProto;
            const char* d = "AUTO";
            switch (p) {
            case 3: d = "ISO 9141-2"; break;
            case 4: d = "ISO 14230-4 (KWP 5BAUD)"; break;
            case 5: d = "ISO 14230-4 (KWP FAST)"; break;
            case 6: d = "ISO 15765-4 (CAN 11/500)"; break;
            case 7: d = "ISO 15765-4 (CAN 29/500)"; break;
            case 8: d = "ISO 15765-4 (CAN 29/250)"; break;
            case 9: d = "ISO 15765-4 (CAN 11/250)"; break;
            }
            std::string s = (sessionAuto ? std::string("AUTO, ") : std::string()) + d + "\r\r>";
            emit(s, t + 5);
            return;
        }
        if (cmd.rfind("AT", 0) == 0) {
            emit("?\r\r>", t + 5);
            return;
        }
        if (cmd == "04" && sessionProto >= 0) {
            if (!vehicle.clearReply.empty()) emit(vehicle.clearReply + "\r\r>", t + vehicle.requestMs);
            return;
        }
        // OBD request "01xx"
        if (cmd.size() == 4 && cmd[0] == '0' && cmd[1] == '1') {
            int pid = (int)strtol(cmd.c_str() + 2, 0, 16);
            if (sessionProto >= 0) {
                emit(pidReply(pid) + "\r\r>", t + vehicle.requestMs);
                return;
            }
            int total = 0;
            int found = -1;
            if (proto == 0) {
                if (coproc.printsProgress) emit("SEARCHING...\r", t + 10);
                for (int p : coproc.autoOrder) {
                    if (isKline(p) && !coproc.autoIncludesKline) continue;
                    int ms = 0;
                    bool ok = tryProtocol(p, ms);
                    total += ms;
                    if (ok) {
                        found = p;
                        break;
                    }
                }
                if (found < 0) {
                    emit("UNABLE TO CONNECT\r\r>", t + total);
                    return;
                }
                sessionProto = found;
                sessionAuto = true;
                emit(pidReply(pid) + "\r\r>", t + total + vehicle.requestMs);
                return;
            }
            int ms = 0;
            bool ok = tryProtocol(proto, ms);
            if (isKline(proto) && proto != 5 && coproc.printsProgress) emit("BUS INIT: ...", t + 10);
            if (!ok) {
                if (isCan(proto)) emit("NO DATA\r\r>", t + ms);
                else if (coproc.printsProgress) emit("ERROR\r\r>", t + ms);
                else if (coproc.splitBusInit) emit("BUS\rINIT:\r...ERROR\r\r>", t + ms);
                else emit("BUS INIT: ...ERROR\r\r>", t + ms);
                return;
            }
            sessionProto = proto;
            sessionAuto = false;
            std::string prefix = (isKline(proto) && proto != 5 && coproc.printsProgress) ? "OK\r" : "";
            emit(prefix + pidReply(pid) + "\r\r>", t + ms + vehicle.requestMs);
            return;
        }
        emit("?\r\r>", t + 5);
    }
};

#endif
