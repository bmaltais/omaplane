cmake_minimum_required(VERSION 3.25)
project(hosting_qt LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Quick Qml Quick3D WaylandCompositor)

add_executable(host src/main.cpp)
qt_add_qml_module(host URI Proto VERSION 1.0 QML_FILES Main.qml Slab.qml FlatSlab.qml)
target_link_libraries(host PRIVATE Qt6::Quick Qt6::Qml Qt6::Quick3D Qt6::WaylandCompositor)

# Test probe: captures the headless output and injects pointer and keyboard.
find_package(PkgConfig REQUIRED)
pkg_check_modules(WL REQUIRED wayland-client xkbcommon)
find_program(SCANNER wayland-scanner REQUIRED)
file(GLOB_RECURSE CARGO_XML "$ENV{HOME}/.cargo/registry/src/*/wayland-protocols-*/*.xml")
set(GEN)
foreach(proto wlr-screencopy-unstable-v1 wlr-virtual-pointer-unstable-v1 virtual-keyboard-unstable-v1)
  set(xml ${CARGO_XML})
  list(FILTER xml INCLUDE REGEX "/${proto}\\.xml$")
  list(GET xml 0 xml)
  add_custom_command(OUTPUT ${proto}.h ${proto}.c
    COMMAND ${SCANNER} client-header ${xml} ${proto}.h
    COMMAND ${SCANNER} private-code ${xml} ${proto}.c DEPENDS ${xml})
  list(APPEND GEN ${proto}.h ${proto}.c)
endforeach()
add_executable(probe tools/probe.cpp ${GEN})
target_include_directories(probe PRIVATE ${CMAKE_CURRENT_BINARY_DIR} ${WL_INCLUDE_DIRS})
target_link_libraries(probe PRIVATE ${WL_LIBRARIES})
