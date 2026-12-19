add_library(smstudio_settings STATIC
    settings/SettingsManager.cpp
    settings/SettingsManager.h
)
target_include_directories(smstudio_settings PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_settings PUBLIC
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    SQLite3::SQLite3
)

add_library(smstudio_media STATIC
    media/GStreamerRuntime.cpp
    media/GStreamerRuntime.h
)
target_include_directories(smstudio_media PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_media PUBLIC Qt6::Core PkgConfig::GSTREAMER)

add_library(smstudio_networking STATIC
    networking/DnsSdServiceAdvertiser.cpp
    networking/DnsSdServiceAdvertiser.h
    networking/WifiSignalMonitor.cpp
    networking/WifiSignalMonitor.h
)
target_include_directories(smstudio_networking PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_networking PUBLIC Qt6::Core Qt6::Network)
if(WIN32)
    target_link_libraries(smstudio_networking PRIVATE wlanapi)
endif()

add_library(smstudio_srt STATIC
    srt/ISrtReceiver.h
    srt/SrtProgramReceiver.cpp
    srt/SrtProgramReceiver.h
)
target_include_directories(smstudio_srt PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_srt PUBLIC
    Qt6::Core
    Qt6::Gui
    smstudio_media
    smstudio_networking
    PkgConfig::GSTREAMER
)

add_library(smstudio_video STATIC
    video/VideoFrameItem.cpp
    video/VideoFrameItem.h
)
target_include_directories(smstudio_video PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_video PUBLIC Qt6::Quick)

add_library(smstudio_projects STATIC
    projects/ProjectManager.cpp
    projects/ProjectManager.h
)
target_include_directories(smstudio_projects PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_projects PUBLIC Qt6::Core)

add_library(smstudio_displays STATIC
    displays/WindowsDisplayManager.cpp
    displays/WindowsDisplayManager.h
)
target_include_directories(smstudio_displays PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_displays PUBLIC Qt6::Core Qt6::Gui)
if(WIN32)
    target_link_libraries(smstudio_displays PRIVATE user32)
endif()

add_library(smstudio_graphics STATIC
    graphics/GraphicsEngine.cpp
    graphics/GraphicsEngine.h
    graphics/QrCodeGenerator.cpp
    graphics/QrCodeGenerator.h
)
target_include_directories(smstudio_graphics PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_graphics PUBLIC
    Qt6::Core
    Qt6::Gui
    smstudio_settings
)

add_library(smstudio_composition STATIC
    composition/ProgramComposition.cpp
    composition/ProgramComposition.h
)
target_include_directories(smstudio_composition PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_composition PUBLIC Qt6::Core Qt6::Gui)

add_library(smstudio_library STATIC
    library/MediaLibrary.cpp
    library/MediaLibrary.h
    library/BackgroundPlaybackEngine.cpp
    library/BackgroundPlaybackEngine.h
)
target_include_directories(smstudio_library PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_library PUBLIC
    Qt6::Core
    Qt6::Gui
    smstudio_composition
    SQLite3::SQLite3
    PkgConfig::GSTREAMER
)

add_library(smstudio_bible STATIC
    bible/BibleModule.cpp
    bible/BibleModule.h
    bible/IBibleModule.h
)
target_include_directories(smstudio_bible PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_bible PUBLIC
    Qt6::Core
    SQLite3::SQLite3
)

add_library(smstudio_worship STATIC
    worship/WorshipPresentationModule.cpp
    worship/WorshipPresentationModule.h
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/../resources/data/default_songs.json"
    PROPERTIES QT_RESOURCE_ALIAS "default_songs.json"
)
qt_add_resources(smstudio_worship default_song_library
    PREFIX "/smstudio"
    FILES "${CMAKE_CURRENT_SOURCE_DIR}/../resources/data/default_songs.json"
)
target_include_directories(smstudio_worship PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_worship PUBLIC
    Qt6::Core
    smstudio_composition
    smstudio_graphics
    SQLite3::SQLite3
)

add_library(smstudio_presentation STATIC
    presentation/PresentationManager.cpp
    presentation/PresentationManager.h
    presentation/PresentationOutputWindow.cpp
    presentation/PresentationOutputWindow.h
)
target_include_directories(smstudio_presentation PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_presentation PUBLIC
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    smstudio_composition
    smstudio_displays
    smstudio_graphics
    smstudio_video
)

add_library(smstudio_module_contracts STATIC
    core/ModuleContracts.cpp
)
target_include_directories(smstudio_module_contracts PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_module_contracts PUBLIC Qt6::Core Qt6::Gui)

add_library(smstudio_transitions STATIC
    transitions/TransitionEngine.cpp
    transitions/TransitionEngine.h
    transitions/ITransitionEngine.h
)
target_include_directories(smstudio_transitions PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_transitions PUBLIC Qt6::Core smstudio_module_contracts)

add_library(smstudio_scenes STATIC
    composition/SceneManager.cpp
    composition/SceneManager.h
)
target_include_directories(smstudio_scenes PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(smstudio_scenes PUBLIC
    Qt6::Core
    Qt6::Gui
    smstudio_composition
    smstudio_graphics
    smstudio_library
    smstudio_settings
    smstudio_transitions
)
target_link_libraries(smstudio_projects PUBLIC
    smstudio_bible
    smstudio_scenes
    smstudio_graphics
    smstudio_settings
    smstudio_worship
)

add_library(smstudio_core STATIC
    core/AppConfig.h
    core/ApplicationController.cpp
    core/ApplicationController.h
    core/ErrorManager.cpp
    core/ErrorManager.h
    core/Logging.cpp
    core/Logging.h
    core/MediaTaskExecutor.cpp
    core/MediaTaskExecutor.h
)
target_include_directories(smstudio_core PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_compile_definitions(smstudio_core PUBLIC SMSTUDIO_VERSION="${PROJECT_VERSION}")
target_link_libraries(smstudio_core PUBLIC
    Qt6::Core
    Qt6::Gui
    smstudio_displays
    smstudio_composition
    smstudio_graphics
    smstudio_bible
    smstudio_worship
    smstudio_library
    smstudio_media
    smstudio_presentation
    smstudio_srt
    smstudio_projects
    smstudio_settings
    smstudio_transitions
    smstudio_scenes
)

foreach(module IN ITEMS audio)
    add_library(smstudio_${module} INTERFACE)
    target_include_directories(smstudio_${module} INTERFACE ${CMAKE_CURRENT_SOURCE_DIR})
    target_link_libraries(smstudio_${module} INTERFACE smstudio_module_contracts)
endforeach()
