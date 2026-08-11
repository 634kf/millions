#!/usr/bin/env bash
set -euo pipefail

METAEDITOR_EXE="/mnt/d/dev_ea/bitrade/mt5/MetaEditor64.exe"

convert_path_argument() {
	local argument="$1"
	local prefix
	local value

	case "$argument" in
		/compile:*|/include:*|/log:*)
			prefix="${argument%%:*}:"
			value="${argument#*:}"

			if [[ "$value" == /* ]]; then
				printf '%s%s\n' "$prefix" "$(wslpath -w "$value")"
			else
				printf '%s%s\n' "$prefix" "$value"
			fi
			;;
		*)
			printf '%s\n' "$argument"
			;;
	esac
}

converted_arguments=()

for argument in "$@"; do
	converted_arguments+=("$(convert_path_argument "$argument")")
done

"$METAEDITOR_EXE" "${converted_arguments[@]}"