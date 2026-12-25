# The on-device language model: llama.cpp (the git submodule next to this file) built into one
# library, libgemma_bridge.so, with our small JNI bridge (gemma_bridge.cpp) on top.
cmake_minimum_required(VERSION 3.22.1)
project(gemma_bridge C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Always optimised: an unoptimised (debug) llama.cpp takes minutes per answer.
set(CMAKE_BUILD_TYPE Release)

# Only the library: no tools, tests, server, downloads or OpenMP (it stalls on TV chips).
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_COMMON OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_APP OFF CACHE BOOL "" FORCE)
set(LLAMA_OPENSSL OFF CACHE BOOL "" FORCE)
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
# Built on a Mac for TV chips: never tune for the build machine.
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)

# 32-bit ARM (most TV boxes): NEON with VFPv4, and no llamafile kernels (they need half-float
# instructions only 64-bit ARM has).
if(ANDROID_ABI STREQUAL "armeabi-v7a")
    add_compile_options(-mfpu=neon-vfpv4)
    set(GGML_LLAMAFILE OFF CACHE BOOL "" FORCE)
endif()

add_subdirectory(llama.cpp)

add_library(gemma_bridge SHARED gemma_bridge.cpp)
target_link_libraries(gemma_bridge PRIVATE llama android log)
# Stripped when linked: unstripped it was 59 MB in the APK (the app's packaging didn't strip it),
# about 6 MB stripped. Crash stacks still name our JNI functions (they're exported).
target_link_options(gemma_bridge PRIVATE -Wl,--strip-all)
# Loadable on devices with 16 KB memory pages (llama and ggml are static, so they're in this library).
target_link_options(gemma_bridge PRIVATE "-Wl,-z,max-page-size=16384")
