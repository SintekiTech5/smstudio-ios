cmake_minimum_required(VERSION 3.24)

project(SMSTUDIO_DESKTOP
    VERSION 0.1.0
    DESCRIPTION "SMSTUDIO DESKTOP broadcast production foundation"
    LANGUAGES CXX
)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

include(CTest)
find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 QuickDialogs2 QuickEffects Test)
qt_policy(SET QTP0001 NEW)
qt_policy(SET QTP0004 NEW)
find_package(SQLite3 REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(GSTREAMER REQUIRED IMPORTED_TARGET
    gstreamer-1.0>=1.20
    gstreamer-app-1.0>=1.20
    gstreamer-video-1.0>=1.20
)
pkg_get_variable(GSTREAMER_PREFIX gstreamer-1.0 prefix)

add_subdirectory(src)

qt_add_executable(smstudio_desktop WIN32
    src/main.cpp
)

if(WIN32)
    target_sources(smstudio_desktop PRIVATE resources/icons/smstudio.rc)
endif()

qt_add_qml_module(smstudio_desktop
    URI SMStudio.Desktop
    VERSION 1.0
    QML_FILES
        resources/qml/Main.qml
        resources/qml/CompositionView.qml
        resources/qml/CompositionScene.qml
        resources/qml/GraphicsPage.qml
        resources/qml/BiblePage.qml
        resources/qml/PresentationPage.qml
        resources/qml/MediaLibraryPage.qml
        resources/qml/DisplaysPage.qml
        resources/qml/StudioWorkspace.qml
        resources/qml/AdvancedStudioWorkspace.qml
        resources/qml/ScriptureDialog.qml
        resources/qml/ProjectsPage.qml
        resources/qml/TemplatesPage.qml
        resources/qml/TemplateEditDialog.qml
        resources/qml/SettingsPage.qml
        resources/qml/ModulePlaceholder.qml
        resources/qml/components/NavItem.qml
        resources/qml/components/PanelCard.qml
        resources/qml/components/SrtConnectionPanel.qml
        resources/qml/components/StatusPill.qml
        resources/qml/components/CursorButton.qml
        resources/qml/components/CursorToolButton.qml
        resources/qml/components/CursorTabButton.qml
        resources/qml/components/CursorComboBox.qml
        resources/qml/components/TemplateComboBox.qml
        resources/qml/components/CursorCheckBox.qml
        resources/qml/components/CursorMenuItem.qml
        resources/qml/components/AlertTickerComboBox.qml
        resources/qml/components/AlertTickerText.qml
        resources/qml/components/AlertTickerDialog.qml
        resources/qml/components/TextOverlayDialog.qml
        resources/qml/components/SongLibraryDialog.qml
        resources/qml/components/BackgroundChooserDialog.qml
    RESOURCES
        resources/icons/android-logo.png
)

target_link_libraries(smstudio_desktop PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::QuickDialogs2
    Qt6::QuickEffects
    smstudio_video
    smstudio_core
    smstudio_module_contracts
)

target_compile_definitions(smstudio_desktop PRIVATE
    SMSTUDIO_VERSION="${PROJECT_VERSION}"
)

if(WIN32)
    find_program(GSTREAMER_DEPLOY_OBJDUMP NAMES objdump.exe REQUIRED)
    add_custom_command(TARGET smstudio_desktop POST_BUILD
        COMMAND ${CMAKE_COMMAND}
            "-DAPP_EXECUTABLE=$<TARGET_FILE:smstudio_desktop>"
            "-DGSTREAMER_PREFIX=${GSTREAMER_PREFIX}"
            "-DDEPENDENCY_SCANNER=${GSTREAMER_DEPLOY_OBJDUMP}"
            -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/DeployWindowsRuntime.cmake"
        VERBATIM
    )
endif()

if(MSVC)
    target_compile_options(smstudio_desktop PRIVATE /W4 /permissive-)
else()
    target_compile_options(smstudio_desktop PRIVATE -Wall -Wextra -Wpedantic)
endif()

if(BUILD_TESTING)
    add_subdirectory(tests)
endif()
