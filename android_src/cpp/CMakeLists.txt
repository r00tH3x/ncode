cmake_minimum_required(VERSION 3.18)
project(node_bridge CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(node_bridge SHARED node_bridge.cpp)

add_library(libnode SHARED IMPORTED)
set_target_properties(
  libnode
  PROPERTIES IMPORTED_LOCATION
  "${CMAKE_CURRENT_SOURCE_DIR}/libnode/bin/${ANDROID_ABI}/libnode.so"
)

target_include_directories(
  node_bridge
  PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/libnode/include/node"
)

find_library(log-lib log)

target_link_libraries(node_bridge libnode ${log-lib})
target_compile_options(node_bridge PRIVATE -Wall -Wextra)
target_link_options(node_bridge PRIVATE "-Wl,-z,max-page-size=16384")
