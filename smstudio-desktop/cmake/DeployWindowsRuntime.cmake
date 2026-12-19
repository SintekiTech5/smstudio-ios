if(NOT DEFINED APP_EXECUTABLE OR NOT DEFINED GSTREAMER_PREFIX)
    message(FATAL_ERROR "APP_EXECUTABLE and GSTREAMER_PREFIX are required.")
endif()
if(DEFINED DEPENDENCY_SCANNER)
    set(CMAKE_GET_RUNTIME_DEPENDENCIES_TOOL "objdump")
    set(CMAKE_GET_RUNTIME_DEPENDENCIES_COMMAND "${DEPENDENCY_SCANNER}")
endif()
if(POLICY CMP0207)
    cmake_policy(SET CMP0207 NEW)
endif()

file(REAL_PATH "${GSTREAMER_PREFIX}" GSTREAMER_ROOT)
set(GSTREAMER_BIN "${GSTREAMER_ROOT}/bin")
set(GSTREAMER_PLUGIN_DIR "${GSTREAMER_ROOT}/lib/gstreamer-1.0")
set(GSTREAMER_PLUGIN_SCANNER "${GSTREAMER_ROOT}/libexec/gstreamer-1.0/gst-plugin-scanner.exe")
get_filename_component(APP_DIRECTORY "${APP_EXECUTABLE}" DIRECTORY)

if(NOT EXISTS "${GSTREAMER_PLUGIN_SCANNER}")
    message(FATAL_ERROR "GStreamer plugin scanner was not found: ${GSTREAMER_PLUGIN_SCANNER}")
endif()

file(GLOB GSTREAMER_PLUGINS LIST_DIRECTORIES FALSE
    "${GSTREAMER_PLUGIN_DIR}/*.dll"
)
if(NOT GSTREAMER_PLUGINS)
    message(FATAL_ERROR "No GStreamer plugins were found: ${GSTREAMER_PLUGIN_DIR}")
endif()

file(GET_RUNTIME_DEPENDENCIES
    RESOLVED_DEPENDENCIES_VAR resolved_dependencies
    UNRESOLVED_DEPENDENCIES_VAR unresolved_dependencies
    CONFLICTING_DEPENDENCIES_PREFIX runtime_conflicts
    EXECUTABLES "${APP_EXECUTABLE}"
    MODULES "${GSTREAMER_PLUGIN_SCANNER}" ${GSTREAMER_PLUGINS}
    DIRECTORIES "${GSTREAMER_BIN}"
    PRE_EXCLUDE_REGEXES "^api-ms-" "^ext-ms-"
    POST_EXCLUDE_REGEXES ".*[Ww]indows[/\\\\].*"
)

if(unresolved_dependencies)
    list(JOIN unresolved_dependencies ", " unresolved_list)
    message(FATAL_ERROR "Unresolved runtime dependencies: ${unresolved_list}")
endif()

foreach(conflicting_filename IN LISTS runtime_conflicts_FILENAMES)
    set(conflicting_variable "runtime_conflicts_${conflicting_filename}")
    set(conflicting_paths "${${conflicting_variable}}")
    list(GET conflicting_paths 0 first_path)
    file(SHA256 "${first_path}" first_hash)
    foreach(conflicting_path IN LISTS conflicting_paths)
        file(SHA256 "${conflicting_path}" conflicting_hash)
        if(NOT conflicting_hash STREQUAL first_hash)
            message(FATAL_ERROR
                "Different runtime files conflict for ${conflicting_filename}: ${conflicting_paths}")
        endif()
    endforeach()
endforeach()

foreach(dependency IN LISTS resolved_dependencies)
    cmake_path(IS_PREFIX GSTREAMER_BIN "${dependency}" NORMALIZE is_gstreamer_dependency)
    if(is_gstreamer_dependency)
        get_filename_component(dependency_name "${dependency}" NAME)
        if(EXISTS "${APP_DIRECTORY}/${dependency_name}")
            file(SHA256 "${dependency}" source_hash)
            file(SHA256 "${APP_DIRECTORY}/${dependency_name}" deployed_hash)
            if(NOT source_hash STREQUAL deployed_hash)
                message(FATAL_ERROR "Runtime dependency conflicts with deployed file: ${dependency_name}")
            endif()
        else()
            file(COPY_FILE "${dependency}" "${APP_DIRECTORY}/${dependency_name}" ONLY_IF_DIFFERENT)
        endif()
    endif()
endforeach()

file(COPY "${GSTREAMER_PLUGIN_DIR}" DESTINATION "${APP_DIRECTORY}/lib")
file(COPY_FILE
    "${GSTREAMER_PLUGIN_SCANNER}"
    "${APP_DIRECTORY}/gst-plugin-scanner.exe"
    ONLY_IF_DIFFERENT
)
