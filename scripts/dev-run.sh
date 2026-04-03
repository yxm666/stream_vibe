#!/bin/bash
cd "$(dirname "$0")/.."
swift build && swift run ClaudeIslandApp
