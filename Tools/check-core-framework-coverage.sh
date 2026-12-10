#!/bin/sh
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

set -eu
exec /usr/bin/ruby "$(dirname "$0")/check-package-coverage.rb" "$@"
