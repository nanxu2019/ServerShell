cmake_minimum_required(VERSION 3.5.0)
project(sbmssh)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

add_library(sbmssh SHARED napi_init.cpp)

target_link_libraries(sbmssh PUBLIC libace_napi.z.so libhilog_ndk.z.so ${CMAKE_DL_LIBS})
