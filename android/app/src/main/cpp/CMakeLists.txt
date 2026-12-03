cmake_minimum_required(VERSION 3.22.1)
project(my_finance_demucs LANGUAGES CXX)

set(SDENGINE_JNI ON CACHE BOOL "Build the Demucs JNI bridge" FORCE)
set(SDENGINE_JNI_CLASS "com/example/my_finance/DemucsNativeEngine" CACHE STRING "JNI bridge class" FORCE)
set(SDENGINE_TOOLS OFF CACHE BOOL "Do not build desktop tools for Android" FORCE)

add_subdirectory(
    "${CMAKE_CURRENT_LIST_DIR}/../../../../../third_party/demucs-android"
    "${CMAKE_CURRENT_BINARY_DIR}/demucs_android"
)
