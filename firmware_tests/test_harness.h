// Minimal test harness shared by the host test programs (virtual clock,
// CHECK macros, test registration and main()). Include once per program.
#ifndef TEST_HARNESS_H
#define TEST_HARNESS_H

#include <cstdio>
#include <vector>

uint64_t g_now = 0;
uint32_t millis() { return (uint32_t)g_now; }
void delay(uint32_t ms) { g_now += ms; }

static int g_failures = 0;
static int g_checks = 0;
static const char* g_test = "";

#define CHECK(cond) do { g_checks++; if (!(cond)) { g_failures++; \
    printf("  FAIL [%s] %s:%d: %s\n", g_test, __FILE__, __LINE__, #cond); } } while (0)
#define CHECK_EQ(a, b) do { g_checks++; long long _a = (long long)(a), _b = (long long)(b); if (_a != _b) { g_failures++; \
    printf("  FAIL [%s] %s:%d: %s == %s (%lld != %lld)\n", g_test, __FILE__, __LINE__, #a, #b, _a, _b); } } while (0)
#define CHECK_STR(hay, needle) do { g_checks++; if (!strstr((hay), (needle))) { g_failures++; \
    printf("  FAIL [%s] %s:%d: \"%s\" not in \"%s\"\n", g_test, __FILE__, __LINE__, (needle), (hay)); } } while (0)
#define TEST(name) static void name(); static struct name##_reg { name##_reg() { tests().push_back({#name, name}); } } name##_inst; static void name()

struct TestCase { const char* name; void (*fn)(); };
static std::vector<TestCase>& tests() { static std::vector<TestCase> t; return t; }

#define TEST_MAIN() \
int main() \
{ \
    for (auto& t : tests()) { \
        g_test = t.name; \
        int before = g_failures; \
        t.fn(); \
        printf("%s %s\n", g_failures == before ? "PASS" : "FAIL", t.name); \
    } \
    printf("\n%d tests, %d checks, %d failures\n", (int)tests().size(), g_checks, g_failures); \
    return g_failures ? 1 : 0; \
}

#endif
