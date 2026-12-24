cmake_minimum_required(VERSION 3.18)
project(n2n_android LANGUAGES C CXX)

set(N2N_ROOT ${CMAKE_CURRENT_SOURCE_DIR})
if(NOT DEFINED N2N_V26_SRC)
    set(N2N_V26_SRC "${N2N_ROOT}/../../../third_party/v26")
endif()
if(NOT DEFINED N2N_V2_SRC)
    set(N2N_V2_SRC "${N2N_ROOT}/../../../third_party/v2")
endif()

find_library(LOG_LIB log)

# ==================== libn2n_v26.so (sinnerliu/n2n6) ====================
if(EXISTS "${N2N_V26_SRC}/src/edge.c")
    file(GLOB N2N26_ALL_C "${N2N_V26_SRC}/src/*.c")
    set(N2N26_SOURCES "")
    foreach(f ${N2N26_ALL_C})
        get_filename_component(fname "${f}" NAME)
        if(NOT fname MATCHES "^(tuntap_|supernode|benchmark|example_|n2n_win32|win)")
            list(APPEND N2N26_SOURCES "${f}")
        endif()
    endforeach()

    add_library(n2n_v26 SHARED
        "${N2N_ROOT}/n2n_android_jni.cpp"
        "${N2N_ROOT}/n2n_android_runner.c"
        "${N2N_ROOT}/tuntap_android_v26.c"
        ${N2N26_SOURCES}
    )

    target_compile_definitions(n2n_v26 PRIVATE
        _GNU_SOURCE
        N2N_HAVE_AES
        N2N_HAVE_CC20
        N2N_VERSION=\"2.3_7.8\"
        N2N_VERSION_FULL=\"2.3_7.8\"
        N2N_OSNAME=\"Android\"
        main=n2n_edge_main
    )

    target_include_directories(n2n_v26 PRIVATE
        "${N2N_ROOT}"
        "${N2N_V26_SRC}/src"
        "${N2N_V26_SRC}/include"
    )

    target_compile_options(n2n_v26 PRIVATE
        $<$<COMPILE_LANGUAGE:C>:-O2 -std=gnu99 -fno-strict-aliasing -ffunction-sections -fdata-sections -Wno-deprecated-declarations -Wno-unused-function>
        $<$<COMPILE_LANGUAGE:CXX>:-O2 -std=c++17>
    )

    target_link_libraries(n2n_v26 PRIVATE ${LOG_LIB} m)
endif()

# ==================== libn2n_v2.so (lucktu/cnn2n v2.8.2) ====================
if(EXISTS "${N2N_V2_SRC}/src/edge.c")
    file(GLOB N2N2_ALL_C "${N2N_V2_SRC}/src/*.c")
    set(N2N2_SOURCES "")
    foreach(f ${N2N2_ALL_C})
        get_filename_component(fname "${f}" NAME)
        if(NOT fname MATCHES "^(tuntap_|supernode|benchmark|example_|edge_utils_win32|win|sn_)")
            list(APPEND N2N2_SOURCES "${f}")
        endif()
    endforeach()

    add_library(n2n_v2 SHARED
        "${N2N_ROOT}/n2n_android_jni.cpp"
        "${N2N_ROOT}/n2n_android_runner.c"
        "${N2N_ROOT}/tuntap_android_v2.c"
        ${N2N2_SOURCES}
    )

    target_compile_definitions(n2n_v2 PRIVATE
        _GNU_SOURCE
        CMAKE_BUILD
        N2N_V2_BUILD
        SKIP_MULTICAST_PEERS_DISCOVERY
        N2N_HAVE_AES
        GIT_RELEASE=\"2.8.2_r558_7e32ff0\"
        PACKAGE_VERSION=\"2.8.2_r558_7e32ff0\"
        PACKAGE_OSNAME=\"Android\"
        N2N_VERSION=\"2.8.2_r558_7e32ff0\"
        N2N_OSNAME=\"Android\"
        main=n2n_edge_main
    )

    target_include_directories(n2n_v2 PRIVATE
        "${N2N_ROOT}"
        "${N2N_V2_SRC}/include"
        "${N2N_V26_SRC}/src"
    )

    target_compile_options(n2n_v2 PRIVATE
        $<$<COMPILE_LANGUAGE:C>:-O2 -std=gnu99 -fno-strict-aliasing -ffunction-sections -fdata-sections -Wno-deprecated-declarations -Wno-unused-function>
        $<$<COMPILE_LANGUAGE:CXX>:-O2 -std=c++17>
    )

    target_link_libraries(n2n_v2 PRIVATE ${LOG_LIB} m)
endif()
