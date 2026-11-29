#!/bin/sh
# usage: .dockerrun.sh "<cmds>"
docker run --rm --platform linux/arm64 -v "$PWD":/w -v termiux_pub:/root/.pub-cache -w /w ghcr.io/cirruslabs/flutter:stable sh -c "$1"
