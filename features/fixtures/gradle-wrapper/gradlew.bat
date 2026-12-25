@echo off
type nul > "%~f0.ran"

where /q gradle
if %ERRORLEVEL% equ 0 (
    call gradle %*
) else (
    echo No Gradle installation found. Please install it from https://gradle.org/install/. >&2
    exit /b 1
)
