/*************************************************************************
* Arduino Library for Freematics ONE+
* Distributed under BSD license
* Visit https://freematics.com for more information
* (C)2012-2019 Developed by Stanley Huang <stanley@freematics.com.au>
*************************************************************************/

#include <Arduino.h>
#include "FreematicsBase.h"
#include "FreematicsOBD.h"
#include "utility/obd_detect.h"

int dumpLine(char* buffer, int len)
{
	int bytesToDump = len >> 1;
	for (int i = 0; i < len; i++) {
		// find out first line end and discard the first line
		if (buffer[i] == '\r' || buffer[i] == '\n') {
			// go through all following \r or \n if any
			while (++i < len && (buffer[i] == '\r' || buffer[i] == '\n'));
			bytesToDump = i;
			break;
		}
	}
	memmove(buffer, buffer + bytesToDump, len - bytesToDump);
	return bytesToDump;
}

uint16_t hex2uint16(const char *p)
{
	char c = *p;
	uint16_t i = 0;
	for (uint8_t n = 0; c && n < 4; c = *(++p)) {
		if (c >= 'A' && c <= 'F') {
			c -= 7;
		} else if (c>='a' && c<='f') {
			c -= 39;
        } else if (c == ' ' && n == 2) {
            continue;
        } else if (c < '0' || c > '9') {
			break;
        }
		i = (i << 4) | (c & 0xF);
		n++;
	}
	return i;
}

byte hex2uint8(const char *p)
{
	byte c1 = *p;
	byte c2 = *(p + 1);
	if (c1 >= 'A' && c1 <= 'F')
		c1 -= 7;
	else if (c1 >= 'a' && c1 <= 'f')
		c1 -= 39;
	else if (c1 < '0' || c1 > '9')
		return 0;

	if (c2 == 0)
		return (c1 & 0xf);
	else if (c2 >= 'A' && c2 <= 'F')
		c2 -= 7;
	else if (c2 >= 'a' && c2 <= 'f')
		c2 -= 39;
	else if (c2 < '0' || c2 > '9')
		return 0;

	return c1 << 4 | (c2 & 0xf);
}

/*************************************************************************
* OBD-II UART Bridge
*************************************************************************/

bool COBD::readPID(byte pid, int& result)
{
	char buffer[64];
	char* data = 0;
	sprintf(buffer, "%02X%02X\r", dataMode, pid);
	// 5.2.0: drop a late reply to an earlier (timed-out) request so it cannot
	// be taken as the answer to this one (it shifted all later replies by one)
	link->flushInput();
	link->send(buffer);
	idleTasks();
	int ret = link->receive(buffer, sizeof(buffer), OBD_TIMEOUT_SHORT);
	if (ret > 0 && !checkErrorMessage(buffer)) {
		char *p = buffer;
		while ((p = strstr(p, "41 "))) {
			p += 3;
			byte curpid = hex2uint8(p);
			if (curpid == pid) {
				errors = 0;
				while (*p && *p != ' ') p++;
				while (*p == ' ') p++;
				if (*p) {
					data = p;
					break;
				}
			}
		}
	}

	if (!data) {
		errors++;
		return false;
	}
	result = normalizeData(pid, data);
	return true;
}

byte COBD::readPID(const byte pid[], byte count, int result[])
{
	byte results = 0;
	for (byte n = 0; n < count; n++) {
		if (readPID(pid[n], result[n])) {
			results++;
		}
	}
	return results;
}

int COBD::readDTC(uint16_t codes[], byte maxCodes)
{
	/*
	Response example:
	0: 43 04 01 08 01 09
	1: 01 11 01 15 00 00 00
	*/
	int codesRead = 0;
	if (!link) return 0;
 	for (int n = 0; n < 6; n++) {
		char buffer[128];
		sprintf(buffer, n == 0 ? "03\r" : "03%02X\r", n);
		link->send(buffer);
		
		if (link->receive(buffer, sizeof(buffer), OBD_TIMEOUT_LONG) > 0) {
			if (!strstr(buffer, "NO DATA")) {
				char *p = strstr(buffer, "43");
				if (p) {
					while (codesRead < maxCodes && *p) {
						p += 6;
						if (*p == '\r') {
							p = strchr(p, ':');
							if (!p) break;
							p += 2;
						}
						uint16_t code = hex2uint16(p);
						if (code == 0) break;
						codes[codesRead++] = code;
					}
				}
				break;
			}
		}
	}
	return codesRead;
}

void COBD::clearDTC()
{
	char buffer[32];
	link->send("04\r");
	link->receive(buffer, sizeof(buffer), OBD_TIMEOUT_LONG);
}

int COBD::normalizeData(byte pid, char* data)
{
	int result;
	switch (pid) {
	case PID_RPM:
	case PID_EVAP_SYS_VAPOR_PRESSURE: // kPa
		result = getLargeValue(data) >> 2;
		break;
	case PID_FUEL_PRESSURE: // kPa
		result = getSmallValue(data) * 3;
		break;
	case PID_COOLANT_TEMP:
	case PID_INTAKE_TEMP:
	case PID_AMBIENT_TEMP:
	case PID_ENGINE_OIL_TEMP:
		result = getTemperatureValue(data);
		break;
	case PID_THROTTLE:
	case PID_COMMANDED_EGR:
	case PID_COMMANDED_EVAPORATIVE_PURGE:
	case PID_FUEL_LEVEL:
	case PID_RELATIVE_THROTTLE_POS:
	case PID_ABSOLUTE_THROTTLE_POS_B:
	case PID_ABSOLUTE_THROTTLE_POS_C:
	case PID_ACC_PEDAL_POS_D:
	case PID_ACC_PEDAL_POS_E:
	case PID_ACC_PEDAL_POS_F:
	case PID_COMMANDED_THROTTLE_ACTUATOR:
	case PID_ENGINE_LOAD:
	case PID_ABSOLUTE_ENGINE_LOAD:
	case PID_ETHANOL_FUEL:
	case PID_HYBRID_BATTERY_PERCENTAGE:
		result = getPercentageValue(data);
		break;
	case PID_MAF_FLOW: // grams/sec
		result = getLargeValue(data) / 100;
		break;
	case PID_TIMING_ADVANCE:
		result = (int)(getSmallValue(data) / 2) - 64;
		break;
	case PID_DISTANCE: // km
	case PID_DISTANCE_WITH_MIL: // km
	case PID_TIME_WITH_MIL: // minute
	case PID_TIME_SINCE_CODES_CLEARED: // minute
	case PID_RUNTIME: // second
	case PID_FUEL_RAIL_PRESSURE: // kPa
	case PID_ENGINE_REF_TORQUE: // Nm
		result = getLargeValue(data);
		break;
	case PID_CONTROL_MODULE_VOLTAGE: // V
		result = getLargeValue(data) / 1000;
		break;
	case PID_ENGINE_FUEL_RATE: // L/h
		result = getLargeValue(data) / 20;
		break;
	case PID_ENGINE_TORQUE_DEMANDED: // %
	case PID_ENGINE_TORQUE_PERCENTAGE: // %
		result = (int)getSmallValue(data) - 125;
		break;
	case PID_SHORT_TERM_FUEL_TRIM_1:
	case PID_LONG_TERM_FUEL_TRIM_1:
	case PID_SHORT_TERM_FUEL_TRIM_2:
	case PID_LONG_TERM_FUEL_TRIM_2:
	case PID_EGR_ERROR:
		result = ((int)getSmallValue(data) - 128) * 100 / 128;
		break;
	case PID_FUEL_INJECTION_TIMING:
		result = ((int32_t)getLargeValue(data) - 26880) / 128;
		break;
	case PID_CATALYST_TEMP_B1S1:
	case PID_CATALYST_TEMP_B2S1:
	case PID_CATALYST_TEMP_B1S2:
	case PID_CATALYST_TEMP_B2S2:
		result = getLargeValue(data) / 10 - 40;
		break;
	case PID_AIR_FUEL_EQUIV_RATIO: // 0~200
		result = (long)getLargeValue(data) * 200 / 65536;
		break;
	case PID_ODOMETER:
		if (strlen(data) < 11)
			result = -1;
		else
			result = (uint32_t)hex2uint8(data) << 24 | (uint32_t)hex2uint8(data + 3) << 16 | (uint32_t)hex2uint8(data + 6) << 8 | hex2uint8(data + 9);
		break;
	default:
		result = getSmallValue(data);
	}
	return result;
}

char* COBD::getResponse(byte& pid, char* buffer, byte bufsize)
{
	if (!link) return 0;
	while (link->receive(buffer, bufsize, OBD_TIMEOUT_SHORT) > 0) {
		char *p = buffer;
		while ((p = strstr(p, "41 "))) {
		    p += 3;
		    byte curpid = hex2uint8(p);
		    if (pid == 0) pid = curpid;
		    if (curpid == pid) {
		        errors = 0;
		        p += 2;
		        if (*p == ' ')
		            return p + 1;
		    }
		}
	}
	return 0;
}

void COBD::enterLowPowerMode()
{
  	char buf[32];
	if (link) {
		reset();
		delay(1000);	
		link->sendCommand("ATLP\r", buf, sizeof(buf), 1000);
	}
}


void COBD::leaveLowPowerMode()
{
	// send any command to wake up
	char buf[32];
	if (!link) return;
	for (byte n = 0; n < 30 && !link->sendCommand("ATI\r", buf, sizeof(buf), 1000); n++);
}

char* COBD::getResultValue(char* buf)
{
	char* p = buf;
	for (;;) {
		if (isdigit(*p) || *p == '-') {
			return p;
		}
		p = strchr(p, '\r');
		if (!p) break;
		if (*(++p) == '\n') p++;
	}
	return 0;
}

float COBD::getVoltage()
{
    char buf[32];
	if (link && link->sendCommand("ATRV\r", buf, sizeof(buf), 500) > 0) {
		char* p = getResultValue(buf);
		if (p) return (float)atof(p);
    }
    return 0;
}

bool COBD::getVIN(char* buffer, byte bufsize)
{
	for (byte n = 0; n < 2; n++) {
		if (link && link->sendCommand("0902\r", buffer, bufsize, OBD_TIMEOUT_LONG)) {
			int len = hex2uint16(buffer);
			char *p = strstr(buffer + 4, "0: 49 02 01");
			if (p) {
				char *q = buffer;
				p += 11; // skip the header
				do {
					while (*(++p) == ' ');
					for (;;) {
						*(q++) = hex2uint8(p);
						while (*p && *p != ' ') p++;
						while (*p == ' ') p++;
						if (!*p || *p == '\r') break;
					}
					p = strchr(p, ':');
				} while(p);
				*q = 0;
				if (q - buffer == len - 3) {
					return true;
				}
			}
		}
		delay(100);
	}
    return false;
}

bool COBD::isValidPID(byte pid)
{
	pid--;
	byte i = pid >> 3;
	byte b = 0x80 >> (pid & 0x7);
	return (pidmap[i] & b) != 0;
}

void COBD::finishInit(uint8_t result, uint32_t startTime, const char* reply)
{
	lastInit.result = result;
	lastInit.durationMs = millis() - startTime;
	if (reply) obdExcerpt(reply, lastInit.reply, sizeof(lastInit.reply));
}

bool COBD::probePID(byte pid, uint16_t timeout, uint8_t minBytes, char* buffer, int bufsize)
{
	char cmd[8];
	sprintf(cmd, "%02X%02X\r", dataMode, pid);
	link->flushInput();
	uint32_t t = millis();
	link->send(cmd);
	idleTasks();
	int len = link->receive(buffer, bufsize, timeout);
	lastInit.responseMs = (uint16_t)min((uint32_t)65535, (uint32_t)(millis() - t));
	lastInit.probes++;
	if (len <= 0) {
		buffer[0] = 0;
		// the co-processor reported bus activity ("BUS INIT: ...") but no
		// final answer arrived in time
		lastInit.result = (link->progressSeen & LINK_PROGRESS_BUS_INIT) ? OBD_INIT_BUS_INIT : OBD_INIT_TIMEOUT;
		return false;
	}
	if (obdReplyHasPid(buffer, pid, minBytes)) {
		lastInit.result = OBD_INIT_OK;
		return true;
	}
	uint8_t code = obdClassifyReply(buffer);
	if (code == OBD_INIT_BUS_ERROR && (link->progressSeen & LINK_PROGRESS_BUS_INIT)) {
		// "BUS INIT: ...ERROR" after the link layer discarded the progress text
		code = OBD_INIT_BUS_INIT;
	}
	lastInit.result = code == OBD_INIT_OK ? OBD_INIT_INVALID : code;
	return false;
}

bool COBD::init(OBD_PROTOCOLS protocol, bool quick, const OBD_INIT_OPTIONS* opts)
{
	const char *initcmd[] = {"ATE0\r", "ATH0\r"};
	char buffer[128];
	bool success = false;
	uint32_t startTime = millis();

	memset(&lastInit, 0, sizeof(lastInit));
	lastInit.protocol = (uint8_t)protocol;
	if (!link) {
		finishInit(OBD_INIT_NO_LINK, startTime, 0);
		return false;
	}

	m_state = OBD_DISCONNECTED;
	// 5.2.0: discard stale bytes (a late reply from a previous attempt would
	// otherwise be read as the answer to ATZ and shift every later reply)
	link->flushInput();
	for (byte n = 0; n < 3; n++) {
		if (link->sendCommand("ATZ\r", buffer, sizeof(buffer), OBD_TIMEOUT_SHORT)) {
			success = true;
			break;
		}
	}
	if (!success) {
		finishInit(OBD_INIT_NO_ADAPTER, startTime, 0);
		return false;
	}
	for (byte i = 0; i < sizeof(initcmd) / sizeof(initcmd[0]); i++) {
		link->flushInput();
		link->sendCommand(initcmd[i], buffer, sizeof(buffer), OBD_TIMEOUT_SHORT);
	}
	if (protocol != PROTO_AUTO) {
		link->flushInput();
		sprintf(buffer, "ATSP %X\r", protocol);
		if (!link->sendCommand(buffer, buffer, sizeof(buffer), OBD_TIMEOUT_SHORT) || !strstr(buffer, "OK")) {
			finishInit(OBD_INIT_PROTO_REJECTED, startTime, buffer);
			return false;
		}
	}
	// 5.2.0: adapter configuration requested by the caller. Only "AT"
	// commands are accepted here, so nothing is ever sent to an ECU.
	if (opts && opts->extraCmds) {
		for (byte i = 0; i < opts->extraCount && i < 8; i++) {
			const char* cmd = opts->extraCmds[i];
			if (!cmd || strncmp(cmd, "AT", 2)) continue;
			char tx[24];
			snprintf(tx, sizeof(tx), "%s\r", cmd);
			link->flushInput();
			if (link->sendCommand(tx, buffer, sizeof(buffer), OBD_TIMEOUT_SHORT) > 0 && strstr(buffer, "OK")) {
				lastInit.extraAccepted |= (1 << i);
			} else {
				lastInit.extraRejected |= (1 << i);
			}
		}
	}
	if (protocol == PROTO_J1939) {
		m_state = OBD_CONNECTED;
		errors = 0;
		finishInit(OBD_INIT_OK, startTime, 0);
		return true;
	}

	success = false;
	if (opts) {
		// 5.2.0: protocol-specific probe timeout, attempts and recovery delay.
		// "0100" is mandatory for every OBD-II ECU, so it validates real ECU
		// communication without depending on an optional PID.
		uint16_t timeout = opts->probeTimeout ? opts->probeTimeout : OBD_TIMEOUT_SHORT;
		byte attempts = opts->probeAttempts ? opts->probeAttempts : (quick ? 1 : 2);
		byte pid = opts->probe0100 ? 0x00 : PID_SPEED;
		byte minBytes = opts->probe0100 ? 4 : 1;
		for (byte n = 0; n < attempts; n++) {
			if (n > 0 && opts->retryDelay) {
				// let the bus become idle (K-Line W5 / P3) before the next init
				for (uint32_t t = millis(); millis() - t < opts->retryDelay; ) {
					idleTasks();
					delay(20);
				}
			}
			if (probePID(pid, timeout, minBytes, buffer, sizeof(buffer))) {
				success = true;
				break;
			}
			// the co-processor does not support this protocol: retrying cannot help
			if (lastInit.result == OBD_INIT_REJECTED_CMD) break;
			// a definitive answer for this protocol (e.g. "NO DATA" on CAN)
			if (opts->retryMask && !(opts->retryMask & (1 << lastInit.result))) break;
		}
	} else {
		// original behaviour: "010D" with OBD_TIMEOUT_SHORT, 1 or 2 probes
		byte attempts = quick ? 1 : 2;
		for (byte n = 0; n < attempts; n++) {
			if (probePID(PID_SPEED, OBD_TIMEOUT_SHORT, 1, buffer, sizeof(buffer))) {
				success = true;
				break;
			}
		}
	}
	if (!success) {
		errors++;
		finishInit(lastInit.result, startTime, buffer);
		return false;
	}
	errors = 0;
	obdExcerpt(buffer, lastInit.reply, sizeof(lastInit.reply));

	// load pid map
	memset(pidmap, 0xff, sizeof(pidmap));
	for (byte i = 0; i < 8; i++) {
		byte pid = i * 0x20;
		sprintf(buffer, "%02X%02X\r", dataMode, pid);
		link->flushInput();
		link->send(buffer);
		if (!link->receive(buffer, sizeof(buffer), OBD_TIMEOUT_LONG) || checkErrorMessage(buffer)) {
			break;
		}
		for (char *p = buffer; (p = strstr(p, "41 ")); ) {
			p += 3;
			if (hex2uint8(p) == pid) {
				p += 2;
				for (byte n = 0; n < 4 && *(p + n * 3) == ' '; n++) {
					pidmap[i * 4 + n] = hex2uint8(p + n * 3 + 1);
				}
				success = true;
			}
		}
	}

	if (success) {
		m_state = OBD_CONNECTED;
		errors = 0;
	}
	lastInit.result = OBD_INIT_OK;
	lastInit.durationMs = millis() - startTime;
	return success;
}

int COBD::detectProtocol(const OBD_DETECT_CANDIDATE* list, uint8_t count, uint8_t selected,
	OBD_DETECT_CALLBACK callback, void* ctx, uint8_t* bestError)
{
	uint8_t best = OBD_INIT_OK;
	bool klineEvidence = false;
	bool compatDone = false;
	OBD_DETECT_CANDIDATE compat[4];
	uint8_t compatCount = 0;
	uint8_t index = 0;
	if (bestError) *bestError = OBD_INIT_OK;
	if (!link) {
		if (bestError) *bestError = OBD_INIT_NO_LINK;
		return -1;
	}
	for (uint8_t phase = 0; phase < 2; phase++) {
		const OBD_DETECT_CANDIDATE* items = phase == 0 ? list : compat;
		uint8_t itemCount = phase == 0 ? count : compatCount;
		for (uint8_t i = 0; i < itemCount; i++, index++) {
			const OBD_DETECT_CANDIDATE* cand = &items[i];
			const OBD_PROTOCOL_INFO* info = obdProtocolInfo(cand->proto);
			if (!info) continue;
			if (callback && !callback(ctx, OBD_DETECT_EV_START, index, cand, 0)) {
				if (bestError) *bestError = best;
				return -1;
			}
			OBD_INIT_OPTIONS opts;
			obdOptionsFor(info, cand->pass, &opts);
			bool ok = init((OBD_PROTOCOLS)cand->proto, false, &opts);
			if (callback) callback(ctx, OBD_DETECT_EV_END, index, cand, &lastInit);
			if (ok) {
				int proto = cand->proto;
				if (proto == PROTO_AUTO) {
					// identify what the automatic search found
					int found = getProtocol();
					proto = found > 0 ? found : PROTO_AUTO;
				}
				if (bestError) *bestError = OBD_INIT_OK;
				return proto;
			}
			if (obdResultWeight(lastInit.result) > obdResultWeight(best)) best = lastInit.result;
			if ((info->flags & OBD_PF_KLINE) && obdKlineEvidence(lastInit.result)) klineEvidence = true;
			if (lastInit.result == OBD_INIT_NO_ADAPTER || lastInit.result == OBD_INIT_NO_LINK) {
				// the co-processor itself is not answering: nothing else can work
				if (bestError) *bestError = lastInit.result;
				return -1;
			}
			// let the bus settle before the next initialisation (K-Line W5/P3)
			if (callback && !callback(ctx, OBD_DETECT_EV_WAIT, index, cand, 0)) {
				if (bestError) *bestError = best;
				return -1;
			}
			for (uint32_t t = millis(); millis() - t < info->recoveryMs; ) {
				idleTasks();
				delay(20);
			}
		}
		if (phase == 0) {
			if (!klineEvidence || compatDone || !detectKlineCompat) break;
			compatDone = true;
			OBD_DETECT_CANDIDATE tmp[4];
			int n = obdKlineCompatCandidates(selected, tmp, 4);
			compatCount = 0;
			for (int k = 0; k < n; k++) compat[compatCount++] = tmp[k];
			if (!compatCount) break;
		}
	}
	if (bestError) *bestError = best == OBD_INIT_OK ? OBD_INIT_TIMEOUT : best;
	return -1;
}

int COBD::getProtocol(char* desc, int descSize, bool* autoSearch)
{
	char buf[64];
	int proto = -1;
	if (autoSearch) *autoSearch = false;
	if (desc && descSize > 0) desc[0] = 0;
	if (!link) return -1;
	link->flushInput();
	if (link->sendCommand("ATDPN\r", buf, sizeof(buf), OBD_TIMEOUT_SHORT) > 0) {
		proto = obdParseDpn(buf, autoSearch);
	}
	if (desc && descSize > 0) {
		link->flushInput();
		if (link->sendCommand("ATDP\r", buf, sizeof(buf), OBD_TIMEOUT_SHORT) > 0 &&
				obdClassifyReply(buf) == OBD_INIT_OK) {
			obdExcerpt(buf, desc, descSize);
		}
	}
	return proto;
}

void COBD::reset()
{
	char buf[32];
	if (link) link->sendCommand("ATR\r", buf, sizeof(buf), OBD_TIMEOUT_SHORT);
}

void COBD::uninit()
{
	char buf[32];
	if (link) link->sendCommand("ATPC\r", buf, sizeof(buf), OBD_TIMEOUT_SHORT);
}

byte COBD::checkErrorMessage(const char* buffer)
{
	const char *errmsg[] = {"UNABLE", "ERROR", "TIMEOUT", "NO DATA"};
	for (byte i = 0; i < sizeof(errmsg) / sizeof(errmsg[0]); i++) {
		if (strstr(buffer, errmsg[i])) return i + 1;
	}
	return 0;
}

uint8_t COBD::getPercentageValue(char* data)
{
  return (uint16_t)hex2uint8(data) * 100 / 255;
}

uint16_t COBD::getLargeValue(char* data)
{
  return hex2uint16(data);
}

uint8_t COBD::getSmallValue(char* data)
{
  return hex2uint8(data);
}

int16_t COBD::getTemperatureValue(char* data)
{
  return (int)hex2uint8(data) - 40;
}

void COBD::setHeaderID(uint32_t num)
{
	if (link) {
		char buf[32];
		sprintf(buf, "ATSH %X\r", num & 0xffffff);
		link->sendCommand(buf, buf, sizeof(buf), 1000);
		sprintf(buf, "ATCP %X\r", num & 0x1f);
		link->sendCommand(buf, buf, sizeof(buf), 1000);
	}
}

void COBD::sniff(bool enabled)
{
	if (link) {
		char buf[32];
		link->sendCommand(enabled ? "ATM1\r" : "ATM0\r", buf, sizeof(buf), 1000);
	}
}

void COBD::setHeaderFilter(uint32_t num)
{
	if (link) {
		char buf[32];
		sprintf(buf, "ATCF %X\r", num);
		link->sendCommand(buf, buf, sizeof(buf), 1000);
	}
}
	
void COBD::setHeaderMask(uint32_t bitmask)
{
	if (link) {
		char buf[32];
		sprintf(buf, "ATCM %X\r", bitmask);
		link->sendCommand(buf, buf, sizeof(buf), 1000);
	}
}

int COBD::receiveData(byte* buf, int len)
{
	if (!link) return 0;
	int n = 0;
	for (n = 0; n < len; ) {
		int c = link->read();
		if (c == -1 || c == '\r') break;
		buf[n++] = c;
	}
	if (n == 0) return 0;
	int bytes = 0;
	len = n;
	if (buf[0] == '$') {
		for (n = 1; n < len && buf[n] != ','; n++);
		for (; n < len && buf[n] == ','; bytes++) {
			byte d = hex2uint8((const char*)buf + n + 1);
			n += 3;
			if (buf[n] != ',' && buf[n] != '\r') {
				if (d != hex2uint8((const char*)buf + n)) break;
				n += 2;
			}
			buf[bytes] = d;
		}
	} else {
		for (n = 0; n < len; bytes++) {
			buf[bytes] = hex2uint8((const char*)buf + n);
			n += 2;
			if (buf[n++] != ' ') break;
		}
	}
	return bytes;
}

void COBD::setCANID(uint16_t id)
{
	if (link) {
		char buf[32];
		sprintf(buf, "ATSH %X\r", id);
		link->sendCommand(buf, buf, sizeof(buf), 1000);
	}
}

int COBD::sendCANMessage(byte msg[], int len, char* buf, int bufsize)
{
	if (!link) return 0;
	char cmd[258];
	if (len * 2 >= sizeof(cmd) - 1) len = sizeof(cmd) / 2 - 2; 
	for (int n = 0; n < len; n++) {
		sprintf(cmd + n * 2, "%02X", msg[n]); 
	}
	cmd[len * 2] = '\r';
	cmd[len * 2 + 1] = 0;
	return link->sendCommand(cmd, buf, bufsize, 100);
}
