#!/bin/bash
set -e

mkdir pip_wheels && cd pip_wheels

pip download --platform linux_aarch64 --only-binary=:all: --python-version 310 \
  psutil