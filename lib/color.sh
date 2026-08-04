#!/usr/bin/env bash
# color.sh — terminal color helpers, respecting NO_COLOR and non-tty

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    HCL_BOLD=$'\033[1m'
    HCL_DIM=$'\033[2m'
    HCL_RED=$'\033[31m'
    HCL_YELLOW=$'\033[33m'
    HCL_GREEN=$'\033[32m'
    HCL_BLUE=$'\033[34m'
    HCL_CYAN=$'\033[36m'
    HCL_RESET=$'\033[0m'
else
    HCL_BOLD=""; HCL_DIM=""; HCL_RED=""; HCL_YELLOW=""
    HCL_GREEN=""; HCL_BLUE=""; HCL_CYAN=""; HCL_RESET=""
fi
