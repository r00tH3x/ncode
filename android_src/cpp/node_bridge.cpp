#include <android/log.h>
#include <fcntl.h>
#include <jni.h>
#include <pthread.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstdlib>
#include <cstring>
#include <stdlib.h>
#include <string>
#include <vector>

#include "node.h"

namespace {

constexpr const char* kLogTag = "NcodeNode";
constexpr size_t kMaxLogBytes = 512 * 1024;

int gLogFd = -1;
int gPipeReadFd = -1;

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
    if (written <= 0) {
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

void* logReaderThread(void* /* arg */) {
  char buffer[4096];
  size_t total = 0;
  for (;;) {
    const ssize_t count = read(gPipeReadFd, buffer, sizeof(buffer));
    if (count <= 0) {
      break;
    }
    if (gLogFd >= 0) {
      writeAll(gLogFd, buffer, static_cast<size_t>(count));
      total += static_cast<size_t>(count);
      if (total > kMaxLogBytes) {
        if (ftruncate(gLogFd, 0) == 0) {
          lseek(gLogFd, 0, SEEK_SET);
          total = 0;
        }
      }
    }
  }
  return nullptr;
}

bool startLogging(const std::string& logPath) {
  gLogFd = open(logPath.c_str(), O_WRONLY | O_CREAT | O_APPEND, 0600);
  if (gLogFd < 0) {
    __android_log_write(ANDROID_LOG_ERROR, kLogTag, "Cannot open Node log file");
    return false;
  }

  int pipeFds[2] = {-1, -1};
  if (pipe(pipeFds) != 0) {
    __android_log_write(ANDROID_LOG_ERROR, kLogTag, "Cannot create stdout pipe");
    return false;
  }
  gPipeReadFd = pipeFds[0];

  setvbuf(stdout, nullptr, _IONBF, 0);
  setvbuf(stderr, nullptr, _IONBF, 0);
  dup2(pipeFds[1], STDOUT_FILENO);
  dup2(pipeFds[1], STDERR_FILENO);
  if (pipeFds[1] > STDERR_FILENO) {
    close(pipeFds[1]);
  }

  pthread_t thread;
  if (pthread_create(&thread, nullptr, logReaderThread, nullptr) != 0) {
    __android_log_write(ANDROID_LOG_ERROR, kLogTag, "Cannot start log reader");
    return false;
  }
  pthread_detach(thread);
  return true;
}

void applyEnvironment(JNIEnv* env, jobjectArray envPairs) {
  if (envPairs == nullptr) {
    return;
  }
  const jsize count = env->GetArrayLength(envPairs);
  for (jsize index = 0; index < count; ++index) {
    jstring item = static_cast<jstring>(env->GetObjectArrayElement(envPairs, index));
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
    jstring item = static_cast<jstring>(env->GetObjectArrayElement(jArguments, index));
    if (item == nullptr) {
      argumentStorage.emplace_back();
      continue;
    }
    argumentStorage.push_back(toStdString(env, item));
    env->DeleteLocalRef(item);
  }
  if (argumentStorage.size() < 2) {
    __android_log_write(ANDROID_LOG_ERROR, kLogTag, "Missing Node script argument");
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
    // Tetap lanjut tanpa file log; stdout/stderr akan hilang.
  }

  const std::string cwd = toStdString(env, jCwd);
  applyEnvironment(env, jEnvironment);
  if (!cwd.empty() && chdir(cwd.c_str()) != 0) {
    appendLogLine("chdir failed for working directory");
    return 1;
  }

  appendLogLine("starting Node.js " +
                std::string(NODE_VERSION_STRING) + " (" +
                argumentStorage[1] + ")");
  return static_cast<jint>(node::Start(
      static_cast<int>(argumentStorage.size()), argv.data()));
}
