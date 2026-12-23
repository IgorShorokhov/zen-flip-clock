add_library(zenflip_core STATIC
    src/core/ClockEngine.h
    src/core/ClockEngine.cpp
    src/core/PomodoroEngine.h
    src/core/PomodoroEngine.cpp
    src/core/StopwatchEngine.h
    src/core/StopwatchEngine.cpp
    src/core/SoundEngine.h
    src/core/SoundEngine.cpp
    src/core/ThemeManager.h
    src/core/ThemeManager.cpp
    src/core/XmlConfigStore.h
    src/core/XmlConfigStore.cpp
    src/core/IcsParser.h
    src/core/IcsParser.cpp
    src/core/PlannerStore.h
    src/core/PlannerStore.cpp
    src/core/PlannerApiClient.h
    src/core/PlannerApiClient.cpp
    src/core/PlanSync.h
    src/core/PlanSync.cpp
    src/core/Updater.h
    src/core/Updater.cpp
    src/core/Platform.h
    src/core/Platform.cpp
    src/core/StageTimeline.h
    src/core/StageTimeline.cpp
)

target_include_directories(zenflip_core PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/src/core
)

target_link_libraries(zenflip_core PUBLIC
    Qt6::Core
    Qt6::Gui
    Qt6::Network
)

set(ZENFLIP_UPDATE_SERVER "" CACHE STRING "Server that gives updates to an app without a paired planner")
if(ZENFLIP_UPDATE_SERVER)
    target_compile_definitions(zenflip_core PRIVATE ZENFLIP_UPDATE_SERVER="${ZENFLIP_UPDATE_SERVER}")
endif()

if(Qt6Multimedia_FOUND)
    target_link_libraries(zenflip_core PUBLIC Qt6::Multimedia)
    target_compile_definitions(zenflip_core PUBLIC ZENFLIP_HAS_MULTIMEDIA=1)
endif()

set(ZENFLIP_APP_SOURCES
    src/main.cpp
    src/AppController.h
    src/IconProvider.h
    src/IconProvider.cpp
    src/AppController.cpp
)

if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/resources/resources.qrc")
    list(APPEND ZENFLIP_APP_SOURCES resources/resources.qrc)
endif()

if(APPLE AND NOT IOS)
    set(ZENFLIP_ICNS "${CMAKE_CURRENT_SOURCE_DIR}/resources/zenflip.icns")
    set_source_files_properties("${ZENFLIP_ICNS}" PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
    list(APPEND ZENFLIP_APP_SOURCES "${ZENFLIP_ICNS}")
elseif(WIN32)
    list(APPEND ZENFLIP_APP_SOURCES resources/zenflip.rc)
endif()

qt_add_executable(ZenFlip
    ${ZENFLIP_APP_SOURCES}
)

target_compile_definitions(ZenFlip PRIVATE ZENFLIP_VERSION="${PROJECT_VERSION}")

if(ANDROID)
    math(EXPR ZENFLIP_VERSION_CODE "${PROJECT_VERSION_MAJOR} * 10000 + ${PROJECT_VERSION_MINOR} * 100 + ${PROJECT_VERSION_PATCH}")
    set_target_properties(ZenFlip PROPERTIES
        QT_ANDROID_PACKAGE_NAME "io.zenflip.app"
        QT_ANDROID_MIN_SDK_VERSION 28
        QT_ANDROID_TARGET_SDK_VERSION 34
        QT_ANDROID_COMPILE_SDK_VERSION 34
        QT_ANDROID_VERSION_CODE ${ZENFLIP_VERSION_CODE}
        QT_ANDROID_VERSION_NAME "${PROJECT_VERSION}"
        QT_QML_ROOT_PATH "${CMAKE_CURRENT_SOURCE_DIR}/qml"
    )
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/android")
        set_target_properties(ZenFlip PROPERTIES
            QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android"
        )
    endif()
    if(DEFINED ZENFLIP_ANDROID_OPENSSL_DIR AND EXISTS "${ZENFLIP_ANDROID_OPENSSL_DIR}/android_openssl.cmake")
        include("${ZENFLIP_ANDROID_OPENSSL_DIR}/android_openssl.cmake")
        add_android_openssl_libraries(ZenFlip)
    endif()
elseif(APPLE)
    set_target_properties(ZenFlip PROPERTIES
        MACOSX_BUNDLE TRUE
        MACOSX_BUNDLE_BUNDLE_NAME "ZenFlip"
        MACOSX_BUNDLE_ICON_FILE zenflip.icns
        MACOSX_BUNDLE_GUI_IDENTIFIER "io.zenflip.app"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
        MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}"
    )
elseif(WIN32)
    set_target_properties(ZenFlip PROPERTIES
        WIN32_EXECUTABLE TRUE
    )
endif()

target_link_libraries(ZenFlip PRIVATE
    zenflip_core
    Qt6::Qml
    Qt6::Quick
    Qt6::Svg
)

if(Qt6QuickControls2_FOUND)
    target_link_libraries(ZenFlip PRIVATE Qt6::QuickControls2)
    target_compile_definitions(ZenFlip PRIVATE ZENFLIP_HAS_QUICKCONTROLS2=1)
endif()

install(TARGETS ZenFlip
    BUNDLE DESTINATION .
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
)
