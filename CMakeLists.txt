# ------------------------------------------------------------
# Purpose: build definition — targets, QML module, resources,
# and optional platform integrations.
# UI links: registers the QML interface files with the host
# executable; no runtime UI behaviour lives here.

cmake_minimum_required(VERSION 3.21)
project(desktop-buddy VERSION 0.34.0 LANGUAGES CXX)
# SPDX-License-Identifier: GPL-3.0-or-later
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_AUTOMOC ON)
include(GNUInstallDirs)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 Widgets Network OpenGL)
# True 3D GPU desk trio (QtQuick3D). Optional at build time so a box without it
# still builds and falls back LOUDLY to 2D; the QML module is the runtime bit.
find_package(Qt6 QUIET COMPONENTS Quick3D)
# Global mic shortcut: xdg-desktop-portal GlobalShortcuts over D-Bus
# (KDE Wayland). Optional: without it the KDE custom-shortcut fallback
# (desktop action + kglobalshortcutsrc, written from Settings) still works.
find_package(Qt6 QUIET COMPONENTS DBus)
if(Qt6DBus_FOUND)
  message(STATUS "QtDBus found: portal global mic shortcut enabled")
else()
  message(WARNING "QtDBus NOT found: mic shortcut uses KDE fallback only")
endif()
if(Qt6Quick3D_FOUND)
  message(STATUS "QtQuick3D found: true 3D GPU desk trio enabled")
else()
  message(WARNING "QtQuick3D NOT found (qt6-quick3d-dev / qml6-module-qtquick3d): "
                  "buddy will use LOUD 2D fallback")
endif()
option(WITH_LAYER_SHELL "Overlay via KDE LayerShellQt (Wayland)" ON)
set(HAVE_LAYER_SHELL OFF)
if(WITH_LAYER_SHELL)
  find_package(LayerShellQt QUIET)
  if(LayerShellQt_FOUND)
    set(HAVE_LAYER_SHELL ON)
  else()
    message(WARNING "LayerShellQt not found (liblayershellqtinterface-dev); X11 fallback")
  endif()
endif()
qt_add_executable(desktop-buddy cpp/main.cpp)
set_source_files_properties(qml/Main.qml PROPERTIES QT_RESOURCE_ALIAS Main.qml)
set_source_files_properties(qml/DeskTrio3D.qml PROPERTIES QT_RESOURCE_ALIAS DeskTrio3D.qml)
qt_add_resources(desktop-buddy "buddy_qml" PREFIX "/buddy" FILES qml/Main.qml qml/DeskTrio3D.qml)
target_link_libraries(desktop-buddy PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick
  Qt6::QuickControls2 Qt6::Widgets Qt6::Network Qt6::OpenGL)
if(Qt6Quick3D_FOUND)
  target_link_libraries(desktop-buddy PRIVATE Qt6::Quick3D)
endif()
if(Qt6DBus_FOUND)
  target_compile_definitions(desktop-buddy PRIVATE HAVE_QT_DBUS)
  target_link_libraries(desktop-buddy PRIVATE Qt6::DBus)
endif()
if(HAVE_LAYER_SHELL)
  target_compile_definitions(desktop-buddy PRIVATE HAVE_LAYER_SHELL)
  target_link_libraries(desktop-buddy PRIVATE LayerShellQt::Interface)
endif()
install(TARGETS desktop-buddy RUNTIME DESTINATION lib/desktop-buddy)
install(FILES packaging/desktop-buddy.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES README.md LICENSE docs/CONNECTOR.md docs/VOICE-SETUP.md docs/ANIMATION-DSL.md docs/BRIDGE.md
        DESTINATION ${CMAKE_INSTALL_DATADIR}/doc/desktop-buddy)
install(DIRECTORY characters/ DESTINATION ${CMAKE_INSTALL_DATADIR}/desktop-buddy/characters)
install(PROGRAMS tools/buddyctl.py DESTINATION bin RENAME buddyctl)
install(PROGRAMS tools/buddy_bridge.py DESTINATION bin RENAME buddy-bridge)
install(PROGRAMS packaging/desktop-buddy-install-voice.sh DESTINATION bin RENAME desktop-buddy-install-voice)
install(FILES packaging/desktop-buddy-bridge.service DESTINATION lib/systemd/user)
install(FILES tools/animdsl.py tools/kokoro_say.py DESTINATION lib/desktop-buddy)
