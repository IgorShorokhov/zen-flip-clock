cmake_minimum_required(VERSION 3.22)
project(ZenFlip VERSION 1.3.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC OFF)

include(GNUInstallDirs)

option(BUILD_TESTING "Build ZenFlip unit tests" ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick Network Svg)
find_package(Qt6 QUIET COMPONENTS QuickControls2)
find_package(Qt6 QUIET COMPONENTS Multimedia)

qt_standard_project_setup()

add_subdirectory(app)

if(BUILD_TESTING)
    find_package(Qt6 QUIET COMPONENTS Test)
    if(Qt6Test_FOUND)
        enable_testing()
        add_subdirectory(tests)
    endif()
endif()
