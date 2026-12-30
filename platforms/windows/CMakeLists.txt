cmake_minimum_required(VERSION 3.21)
project(KalasTamilTypewriter LANGUAGES CXX RC)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
# Static CRT: this DLL loads into every application, so it must not require a
# redistributable. The Rust library is built with +crt-static to match.
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

set(KTE_LIB "" CACHE FILEPATH "kalas_tamil_core.lib for the same architecture")
if(NOT EXISTS "${KTE_LIB}")
    message(FATAL_ERROR "Pass -DKTE_LIB=<path to kalas_tamil_core.lib>; scripts/build.ps1 does this.")
endif()

add_library(KalasTamilTypewriter SHARED
    src/dllmain.cpp src/registration.cpp src/text_service.cpp src/kalas_tamil.def src/version.rc)
target_include_directories(KalasTamilTypewriter PRIVATE ../../core/ffi/include)
target_compile_definitions(KalasTamilTypewriter PRIVATE UNICODE _UNICODE _WIN32_WINNT=0x0A00)
target_compile_options(KalasTamilTypewriter PRIVATE /W4 /utf-8 /guard:cf)
target_link_options(KalasTamilTypewriter PRIVATE /guard:cf /DYNAMICBASE /NXCOMPAT)
target_link_libraries(KalasTamilTypewriter PRIVATE
    "${KTE_LIB}" ole32 oleaut32 uuid advapi32 user32 ntdll userenv ws2_32 bcrypt synchronization)

# Needs the keyboard installed and a desktop; see .github/workflows/windows.yml.
add_executable(typing_test EXCLUDE_FROM_ALL test/typing_test.cpp)
target_compile_definitions(typing_test PRIVATE UNICODE _UNICODE _WIN32_WINNT=0x0A00)
target_compile_options(typing_test PRIVATE /W4 /utf-8)
target_link_libraries(typing_test PRIVATE ole32 uuid user32)

add_executable(toggle EXCLUDE_FROM_ALL test/toggle.cpp)
target_compile_definitions(toggle PRIVATE UNICODE _UNICODE _WIN32_WINNT=0x0A00)
target_compile_options(toggle PRIVATE /W4 /utf-8)
target_link_libraries(toggle PRIVATE ole32 uuid user32)
