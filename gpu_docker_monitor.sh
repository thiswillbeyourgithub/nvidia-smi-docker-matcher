#!/usr/bin/env bash

# GPU Docker Process Monitor
# This script maps GPU processes to their Docker containers via /proc/<pid>/cgroup
# Usage: ./gpu_docker_monitor.sh

set -euo pipefail

DOCKER_CMD="docker"
if ! docker ps >/dev/null 2>&1; then
    if sudo docker ps >/dev/null 2>&1; then
        DOCKER_CMD="sudo docker"
    else
        echo "Error: Cannot run docker commands (tried with and without sudo)" >&2
        exit 1
    fi
fi

# Build map: container_id (12-char prefix) -> container_name
declare -A cid_to_name
while IFS=' ' read -r cid name; do
    cid_to_name["$cid"]="$name"
done < <($DOCKER_CMD ps --format '{{.ID}} {{.Names}}')

# pmon -s m: columns are gpu, pid, type, fb(MB), ccl(MB), command
readarray -t pmon_lines < <(nvidia-smi pmon -s m -c 1 | tail -n+3)

declare -a result_lines

for line in "${pmon_lines[@]}"; do
    pid=$(awk '{print $2}' <<< "$line")
    fb_mem=$(awk '{print $4}' <<< "$line")
    process_name=$(awk '{print $6}' <<< "$line")

    [[ -z "$pid" || "$pid" == "-" ]] && continue

    container_found="(host)"

    # cgroup v2: 0::/system.slice/docker-<full_id>.scope
    # cgroup v1: <n>:devices:/docker/<full_id>
    if [[ -r "/proc/$pid/cgroup" ]]; then
        cgroup_content=$(cat "/proc/$pid/cgroup")
        # Try to extract a 64-char hex container ID
        container_id=$(grep -oP '(?<=docker[-/])[a-f0-9]{64}' <<< "$cgroup_content" | head -1 || true)
        if [[ -n "$container_id" ]]; then
            short_id="${container_id:0:12}"
            container_found="${cid_to_name[$short_id]:-(host)}"
        fi
    fi

    result_lines+=("$(printf "%s\t%s\t%s\t%s" "$pid" "$container_found" "${fb_mem:--1}" "$process_name")")
done

echo "PID       DOCKER_CONTAINER              GPU_MEM_MB  PROCESS_CMD"
echo "--------  ----------------------------  ----------  ------------------"

while IFS=$'\t' read -r pid container mem cmd; do
    printf "%-8s  %-28s  %-10s  %s\n" "$pid" "$container" "$mem" "$cmd"
done < <(printf '%s\n' "${result_lines[@]}" | sort -t$'\t' -k3 -rn)
