#!/bin/bash
nautilus_path=$(echo -n "$NAUTILUS_SCRIPT_CURRENT_URI" | sed -e 's/^file:\/\///')
gnome-terminal --working-directory="$nautilus_path"

