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

# Get GPU processes in one pass: gpu_idx, pid, process_name
declare -A pid_memory
while IFS=, read -r pid mem; do
    pid=$(echo "$pid" | xargs)
    mem=$(echo "$mem" | xargs)
    pid_memory[$pid]="$mem"
done < <(nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader,nounits)

readarray -t pmon_lines < <(nvidia-smi pmon -c 1 | tail -n+3)

declare -a result_pids result_containers result_cmds result_memory

for line in "${pmon_lines[@]}"; do
    pid=$(awk '{print $2}' <<< "$line")
    process_name=$(awk '{print $10}' <<< "$line")

    [[ -z "$pid" || "$pid" == "-" ]] && continue

    container_found="N/A"

    # cgroup v2: 0::/system.slice/docker-<full_id>.scope
    # cgroup v1: <n>:devices:/docker/<full_id>
    if [[ -r "/proc/$pid/cgroup" ]]; then
        cgroup_content=$(cat "/proc/$pid/cgroup")
        # Try to extract a 64-char hex container ID
        container_id=$(grep -oP '(?<=docker[-/])[a-f0-9]{64}' <<< "$cgroup_content" | head -1 || true)
        if [[ -n "$container_id" ]]; then
            short_id="${container_id:0:12}"
            container_found="${cid_to_name[$short_id]:-N/A}"
        fi
    fi

    result_pids+=("$pid")
    result_containers+=("$container_found")
    result_cmds+=("$process_name")
    result_memory+=("${pid_memory[$pid]:-N/A}")
done

echo "PID       DOCKER_CONTAINER              GPU_MEM_MB  PROCESS_CMD"
echo "--------  ----------------------------  ----------  ------------------"

for i in "${!result_pids[@]}"; do
    printf "%-8s  %-28s  %-10s  %s\n" \
        "${result_pids[$i]}" \
        "${result_containers[$i]}" \
        "${result_memory[$i]}" \
        "${result_cmds[$i]}"
done
