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

if(Qt6Multimedia_FOUND)
    target_link_libraries(zenflip_core PUBLIC Qt6::Multimedia)
    target_compile_definitions(zenflip_core PUBLIC ZENFLIP_HAS_MULTIMEDIA=1)
endif()

set(ZENFLIP_APP_SOURCES
    src/main.cpp
    src/AppController.h
    src/AppController.cpp
)

if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/resources/resources.qrc")
    list(APPEND ZENFLIP_APP_SOURCES resources/resources.qrc)
endif()

qt_add_executable(ZenFlip
    ${ZENFLIP_APP_SOURCES}
)

if(ANDROID)
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/android")
        set_target_properties(ZenFlip PROPERTIES
            QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android"
        )
    endif()
elseif(APPLE)
    set_target_properties(ZenFlip PROPERTIES
        MACOSX_BUNDLE TRUE
        MACOSX_BUNDLE_BUNDLE_NAME "ZenFlip"
        MACOSX_BUNDLE_GUI_IDENTIFIER "org.zenflip.app"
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
