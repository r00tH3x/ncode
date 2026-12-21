#include <android/log.h>
#include <fcntl.h>
#include <jni.h>
#include <signal.h>
#include <unistd.h>

#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#include "node.h"

namespace {

constexpr const char* kLogTag = "NcodeNode";

int gLogFd = -1;
volatile sig_atomic_t gHandlingFatalSignal = 0;
bool gAtexitRegistered = false;
alignas(16) unsigned char gAltStack[64 * 1024];

std::string toStdString(JNIEnv* env, jstring value) {
  if (value == nullptr) {
    return std::string();
  }
  const char* chars = env->GetStringUTFChars(value, nullptr);
  if (chars == nullptr) {
    return std::string();
  }
  std::string result(chars);
  env->ReleaseStringUTFChars(value, chars);
  return result;
}

void writeAll(int fd, const char* data, size_t length) {
  size_t offset = 0;
  while (offset < length) {
    const ssize_t written = write(fd, data + offset, length - offset);
    if (written < 0) {
      if (errno == EINTR) {
        continue;
      }
      break;
    }
    if (written == 0) {
      break;
    }
    offset += static_cast<size_t>(written);
  }
}

void appendLogLine(const std::string& message) {
  __android_log_write(ANDROID_LOG_INFO, kLogTag, message.c_str());
  if (gLogFd >= 0) {
    const std::string line = "[ncode] " + message + "\n";
    writeAll(gLogFd, line.data(), line.size());
  }
}

// Helper aman untuk signal handler: hanya menulis ke buffer dan write(2).
void signalAppend(char* buffer, size_t capacity, size_t& pos,
                  const char* text) {
  while (*text != '\0' && pos + 1 < capacity) {
    buffer[pos++] = *text++;
  }
}

void signalAppendInt(char* buffer, size_t capacity, size_t& pos, int value) {
  char digits[16];
  size_t count = 0;
  const bool negative = value < 0;
  unsigned int current = negative
      ? static_cast<unsigned int>(-(value + 1)) + 1u
      : static_cast<unsigned int>(value);
  if (current == 0) {
    digits[count++] = '0';
  }
  while (current > 0 && count < sizeof(digits)) {
    digits[count++] = static_cast<char>('0' + (current % 10u));
    current /= 10u;
  }
  if (negative && pos + 1 < capacity) {
    buffer[pos++] = '-';
  }
  while (count > 0 && pos + 1 < capacity) {
    buffer[pos++] = digits[--count];
  }
}

void signalAppendHex(char* buffer, size_t capacity, size_t& pos,
                     uintptr_t value) {
  const char* digits = "0123456789abcdef";
  char out[2 * sizeof(uintptr_t)];
  size_t count = 0;
  if (value == 0) {
    out[count++] = '0';
  }
  while (value > 0 && count < sizeof(out)) {
    out[count++] = digits[value & 0xFu];
    value >>= 4;
  }
  while (count > 0 && pos + 1 < capacity) {
    buffer[pos++] = out[--count];
  }
}

const char* signalName(int sig) {
  switch (sig) {
    case SIGSEGV:
      return "SIGSEGV";
    case SIGABRT:
      return "SIGABRT";
    case SIGBUS:
      return "SIGBUS";
    case SIGILL:
      return "SIGILL";
    case SIGFPE:
      return "SIGFPE";
    default:
      return "SIGNAL";
  }
}

constexpr int kFatalSignals[] = {
    SIGSEGV, SIGABRT, SIGBUS, SIGILL, SIGFPE,
};

void fatalSignalHandler(int sig, siginfo_t* info, void* /* context */) {
  if (gHandlingFatalSignal) {
    signal(sig, SIG_DFL);
    raise(sig);
    _exit(128 + sig);
  }
  gHandlingFatalSignal = 1;

  char line[256];
  size_t pos = 0;
  signalAppend(line, sizeof(line), pos, "\n[ncode] Node.js crash: sinyal ");
  signalAppendInt(line, sizeof(line), pos, sig);
  signalAppend(line, sizeof(line), pos, " (");
  signalAppend(line, sizeof(line), pos, signalName(sig));
  signalAppend(line, sizeof(line), pos, ")");
  if (info != nullptr) {
    signalAppend(line, sizeof(line), pos, ", kode=");
    signalAppendInt(line, sizeof(line), pos, info->si_code);
    if (sig == SIGSEGV || sig == SIGBUS || sig == SIGILL ||
        sig == SIGFPE) {
      signalAppend(line, sizeof(line), pos, ", alamat=0x");
      signalAppendHex(line, sizeof(line), pos,
                      reinterpret_cast<uintptr_t>(info->si_addr));
    }
  }
  signalAppend(line, sizeof(line), pos, "\n");
  if (gLogFd >= 0) {
    writeAll(gLogFd, line, pos);
  }

  struct sigaction action;
  std::memset(&action, 0, sizeof(action));
  action.sa_handler = SIG_DFL;
  sigemptyset(&action.sa_mask);
  sigaction(sig, &action, nullptr);
  raise(sig);
  _exit(128 + sig);
}

void installCrashHandlers() {
  stack_t stack;
  std::memset(&stack, 0, sizeof(stack));
  stack.ss_sp = gAltStack;
  stack.ss_size = sizeof(gAltStack);
  sigaltstack(&stack, nullptr);

  struct sigaction action;
  std::memset(&action, 0, sizeof(action));
  action.sa_sigaction = fatalSignalHandler;
  action.sa_flags = SA_SIGINFO | SA_ONSTACK;
  sigemptyset(&action.sa_mask);
  for (int sig : kFatalSignals) {
    sigaction(sig, &action, nullptr);
  }
  signal(SIGPIPE, SIG_IGN);
}

void logAtExit() {
  if (gLogFd >= 0) {
    const char message[] =
        "[ncode] Node.js keluar lewat exit()/process.exit()\n";
    writeAll(gLogFd, message, sizeof(message) - 1);
  }
}

bool startLogging(const std::string& logPath) {
  if (gLogFd >= 0) {
    close(gLogFd);
    gLogFd = -1;
  }
  gLogFd = open(logPath.c_str(), O_WRONLY | O_CREAT | O_APPEND, 0600);
  if (gLogFd < 0) {
    __android_log_write(ANDROID_LOG_ERROR, kLogTag,
                        "Cannot open Node log file");
    return false;
  }

  // stdout/stderr Node diarahkan langsung ke file log (O_APPEND) agar output
  // terakhir tetap tersimpan walau proses langsung berhenti atau crash.
  setvbuf(stdout, nullptr, _IONBF, 0);
  setvbuf(stderr, nullptr, _IONBF, 0);
  if (dup2(gLogFd, STDOUT_FILENO) < 0 || dup2(gLogFd, STDERR_FILENO) < 0) {
    __android_log_write(ANDROID_LOG_ERROR, kLogTag,
                        "Cannot redirect Node stdout/stderr");
    return false;
  }
  return true;
}

void applyEnvironment(JNIEnv* env, jobjectArray envPairs) {
  if (envPairs == nullptr) {
    return;
  }
  const jsize count = env->GetArrayLength(envPairs);
  for (jsize index = 0; index < count; ++index) {
    jstring item =
        static_cast<jstring>(env->GetObjectArrayElement(envPairs, index));
    if (item == nullptr) {
      continue;
    }
    const std::string pair = toStdString(env, item);
    env->DeleteLocalRef(item);
    const size_t separator = pair.find('=');
    if (separator == std::string::npos || separator == 0) {
      continue;
    }
    const std::string key = pair.substr(0, separator);
    const std::string value = pair.substr(separator + 1);
    setenv(key.c_str(), value.c_str(), 1);
  }
}

}  // namespace

extern "C" JNIEXPORT jint JNICALL
Java_com_nusacode_ncode_NodeRuntimeService_nativeStart(
    JNIEnv* env,
    jobject /* thiz */,
    jobjectArray jArguments,
    jstring jCwd,
    jobjectArray jEnvironment,
    jstring jLogPath) {
  if (jArguments == nullptr) {
    return 1;
  }

  const jsize argumentCount = env->GetArrayLength(jArguments);
  std::vector<std::string> argumentStorage;
  argumentStorage.reserve(static_cast<size_t>(argumentCount));
  for (jsize index = 0; index < argumentCount; ++index) {
    jstring item =
        static_cast<jstring>(env->GetObjectArrayElement(jArguments, index));
    if (item == nullptr) {
      argumentStorage.emplace_back();
      continue;
    }
    argumentStorage.push_back(toStdString(env, item));
    env->DeleteLocalRef(item);
  }
  if (argumentStorage.size() < 2) {
    __android_log_write(ANDROID_LOG_ERROR, kLogTag,
                        "Missing Node script argument");
    return 1;
  }

  // nodejs-mobile/libuv mewajibkan seluruh string argv berada di satu blok
  // memori kontigu (bukan hasil alokasi std::string terpisah).
  size_t totalBytes = 0;
  for (const auto& argument : argumentStorage) {
    totalBytes += argument.size() + 1;
  }
  std::vector<char> argumentBuffer(totalBytes);
  std::vector<char*> argv(argumentStorage.size() + 1, nullptr);
  size_t offset = 0;
  for (size_t index = 0; index < argumentStorage.size(); ++index) {
    const std::string& argument = argumentStorage[index];
    std::memcpy(argumentBuffer.data() + offset, argument.c_str(),
                argument.size() + 1);
    argv[index] = argumentBuffer.data() + offset;
    offset += argument.size() + 1;
  }

  const std::string logPath = toStdString(env, jLogPath);
  if (!startLogging(logPath)) {
    // Tetap lanjut tanpa file log; stdout/stderr Node akan hilang.
  }
  installCrashHandlers();
  if (!gAtexitRegistered) {
    gAtexitRegistered = true;
    std::atexit(logAtExit);
  }

  const std::string cwd = toStdString(env, jCwd);
  applyEnvironment(env, jEnvironment);
  if (!cwd.empty() && chdir(cwd.c_str()) != 0) {
    appendLogLine("chdir gagal untuk folder kerja: " + cwd);
    return 1;
  }

  appendLogLine("starting Node.js " +
                std::string(NODE_VERSION_STRING) + " (" +
                argumentStorage[1] + ")");
  const int exitCode = static_cast<int>(node::Start(
      static_cast<int>(argumentStorage.size()), argv.data()));
  appendLogLine("Node.js berhenti dengan kode " + std::to_string(exitCode));
  return static_cast<jint>(exitCode);
}
