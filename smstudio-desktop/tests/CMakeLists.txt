get_filename_component(QT_INSTALL_PREFIX "${Qt6Core_DIR}/../../.." ABSOLUTE)
find_file(QT_OFFSCREEN_PLUGIN
    NAMES qoffscreen.dll libqoffscreen.so qoffscreen.dylib
    PATHS
        "${QT_INSTALL_PREFIX}/plugins/platforms"
        "${QT_INSTALL_PREFIX}/share/qt6/plugins/platforms"
    NO_DEFAULT_PATH
)
if(QT_OFFSCREEN_PLUGIN)
    get_filename_component(QT_OFFSCREEN_PLUGIN_DIR "${QT_OFFSCREEN_PLUGIN}" DIRECTORY)
else()
    set(QT_OFFSCREEN_PLUGIN_DIR "${QT_INSTALL_PREFIX}/plugins/platforms")
endif()

add_executable(tst_settingsmanager
    tst_settingsmanager.cpp
)
target_link_libraries(tst_settingsmanager PRIVATE
    Qt6::Core
    Qt6::Test
    smstudio_settings
)
add_test(NAME settingsmanager COMMAND tst_settingsmanager)

add_executable(tst_srtprogramreceiver
    tst_srtprogramreceiver.cpp
)
target_link_libraries(tst_srtprogramreceiver PRIVATE
    Qt6::Core
    Qt6::Test
    smstudio_srt
)
add_test(NAME srtprogramreceiver COMMAND tst_srtprogramreceiver)

add_executable(tst_presentation
    tst_presentation.cpp
)
target_link_libraries(tst_presentation PRIVATE
    Qt6::Gui
    Qt6::Test
    smstudio_composition
    smstudio_displays
    smstudio_presentation
)
add_test(NAME presentation COMMAND tst_presentation)

add_executable(tst_graphicsengine
    tst_graphicsengine.cpp
)
target_link_libraries(tst_graphicsengine PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Test
    smstudio_graphics
)
add_test(NAME graphicsengine COMMAND tst_graphicsengine)
set_tests_properties(graphicsengine PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QPA_PLATFORM_PLUGIN_PATH=${QT_OFFSCREEN_PLUGIN_DIR}"
)

add_executable(tst_medialibrary
    tst_medialibrary.cpp
)
target_link_libraries(tst_medialibrary PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Test
    smstudio_library
)
add_test(NAME medialibrary COMMAND tst_medialibrary)
set_tests_properties(medialibrary PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QPA_PLATFORM_PLUGIN_PATH=${QT_OFFSCREEN_PLUGIN_DIR}"
)

add_executable(tst_biblemodule
    tst_biblemodule.cpp
)
target_link_libraries(tst_biblemodule PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Test
    smstudio_bible
    smstudio_composition
)
add_test(NAME biblemodule COMMAND tst_biblemodule)

add_executable(tst_worshippresentation
    tst_worshippresentation.cpp
)
target_link_libraries(tst_worshippresentation PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Test
    smstudio_worship
)
add_test(NAME worshippresentation COMMAND tst_worshippresentation)

add_executable(tst_scenemanager
    tst_scenemanager.cpp
)
target_link_libraries(tst_scenemanager PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Test
    smstudio_scenes
)
add_test(NAME scenemanager COMMAND tst_scenemanager)
set_tests_properties(scenemanager PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QPA_PLATFORM_PLUGIN_PATH=${QT_OFFSCREEN_PLUGIN_DIR}"
)

add_executable(tst_projectmanager
    tst_projectmanager.cpp
)
target_link_libraries(tst_projectmanager PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Test
    smstudio_projects
    smstudio_scenes
)
add_test(NAME projectmanager COMMAND tst_projectmanager)
set_tests_properties(projectmanager PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QPA_PLATFORM_PLUGIN_PATH=${QT_OFFSCREEN_PLUGIN_DIR}"
)

add_executable(tst_emergencycontrols
    tst_emergencycontrols.cpp
)
target_link_libraries(tst_emergencycontrols PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Test
    smstudio_core
)
add_test(NAME emergencycontrols COMMAND tst_emergencycontrols)
set_tests_properties(emergencycontrols PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QPA_PLATFORM_PLUGIN_PATH=${QT_OFFSCREEN_PLUGIN_DIR}"
)
