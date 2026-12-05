/*************************************************************************
* Arduino Library for Freematics ONE/ONE+
* Distributed under BSD license
* Visit http://freematics.com/products/freematics-one for more information
* (C)2012-2017 Stanley Huang <support@freematics.com.au
*************************************************************************/

#ifndef FREEMATICS_OBD
#define FREEMATICS_OBD

#include "utility/OBD.h"

#define OBD_TIMEOUT_SHORT 1000 /* ms */
#define OBD_TIMEOUT_LONG 30000 /* ms */

int dumpLine(char* buffer, int len);
uint16_t hex2uint16(const char *p);
byte hex2uint8(const char *p);

class COBD
{
public:
	void begin(CLink* link) { this->link = link; }
	// initialize OBD-II connection
	// opts (5.2.0, optional): probe timeout/attempts, 0100 validation and
	// adapter configuration commands; nullptr keeps the original behaviour.
	// The outcome of every call is available in lastInit.
	bool init(OBD_PROTOCOLS protocol = PROTO_AUTO, bool quick = false, const OBD_INIT_OPTIONS* opts = 0);
	// protocol negotiated by the co-processor (ATDPN; -1 if unknown) and its
	// description (ATDP) when desc is given (5.2.0)
	int getProtocol(char* desc = 0, int descSize = 0, bool* autoSearch = 0);
	// run one protocol detection round over an ordered candidate list built
	// with obdBuildCandidates() (utility/obd_detect.h). Every attempt uses
	// init() with the protocol's own timing; a K-Line compatibility pass is
	// added when a K-Line ECU showed signs of life. Returns the protocol that
	// answered with a valid 0100 response (PROTO_AUTO if the automatic
	// search succeeded but ATDPN is unknown) or -1; *bestError receives the
	// most informative failure reason (5.2.0).
	int detectProtocol(const OBD_DETECT_CANDIDATE* list, uint8_t count, uint8_t selected,
		OBD_DETECT_CALLBACK callback, void* ctx, uint8_t* bestError);
	// reset OBD-II connection
	void reset();
	// un-initialize OBD-II connection
	void uninit();
	// set serial baud rate
	bool setBaudRate(unsigned long baudrate);
	// get connection state
	OBD_STATES getState() { return m_state; }
	// read specified OBD-II PID value
	bool readPID(byte pid, int& result);
	// read multiple OBD-II PID values, return number of values obtained
	byte readPID(const byte pid[], byte count, int result[]);
	// set device into low power mode
	void enterLowPowerMode();
	// wake up device from low power mode
	void leaveLowPowerMode();
	// read diagnostic trouble codes (return number of DTCs read)
	int readDTC(uint16_t codes[], byte maxCodes = 1);
	// clear diagnostic trouble code
	void clearDTC();
	// get battery voltage (works without ECU)
	float getVoltage();
	// get VIN as a string, buffer length should be >= OBD_RECV_BUF_SIZE
	bool getVIN(char* buffer, byte bufsize);
	// determine if the PID is supported
	bool isValidPID(byte pid);
	// specify custom CAN header ID
	void setHeaderID(uint32_t num);
	// toggle CAN sniffing mode, call setHeaderFilter and setHeaderMask before start sniffing
	void sniff(bool enabled = true);
	// set CAN bus header filter
	void setHeaderFilter(uint32_t num);
	// set CAN bus header filter bitmask
	void setHeaderMask(uint32_t bitmask);
	// receive sniffed data
	int receiveData(byte* buf, int len);
	// set CAN ID for sending message
	void setCANID(uint16_t id);
	// send CAN message
	int sendCANMessage(byte msg[], int len, char* buf, int bufsize);
	// set current PID mode
	byte dataMode = 1;
	// occurrence of errors
	byte errors = 0;
	// bit map of supported PIDs
	byte pidmap[4 * 8] = {0};
	// link object pointer
	CLink* link = 0;
	// outcome of the last init() call (5.2.0)
	OBD_INIT_REPORT lastInit = {};
	// allow detectProtocol() to append the K-Line compatibility pass (5.2.0)
	bool detectKlineCompat = true;
protected:
	// send a probe request and validate a positive mode 01 response (5.2.0)
	bool probePID(byte pid, uint16_t timeout, uint8_t minBytes, char* buffer, int bufsize);
	void finishInit(uint8_t result, uint32_t startTime, const char* reply);
	virtual void idleTasks() { delay(5); }
	char* getResponse(byte& pid, char* buffer, byte bufsize);
	uint8_t getPercentageValue(char* data);
	uint16_t getLargeValue(char* data);
	uint8_t getSmallValue(char* data);
	int16_t getTemperatureValue(char* data);
	int normalizeData(byte pid, char* data);
	byte checkErrorMessage(const char* buffer);
	char* getResultValue(char* buf);
	OBD_STATES m_state = OBD_DISCONNECTED;
};

#endif
