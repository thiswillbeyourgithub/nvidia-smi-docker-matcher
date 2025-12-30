#!/usr/bin/env bash

# GPU Docker Process Monitor
# This script maps GPU processes to their Docker containers
# Usage: ./gpu_docker_monitor.sh

set -euo pipefail

# Detect if sudo is needed for docker commands
# Try docker ps without sudo first, if it fails, we need sudo
DOCKER_CMD="docker"
if ! docker ps >/dev/null 2>&1; then
    if sudo docker ps >/dev/null 2>&1; then
        DOCKER_CMD="sudo docker"
    else
        echo "Error: Cannot run docker commands (tried with and without sudo)" >&2
        exit 1
    fi
fi

# Get GPU processes: PIDs and process names
# nvidia-smi pmon -c 1 outputs process monitoring info
# tail -n+3 skips the first 2 header lines
# We extract PIDs (column 2) and process names (column 10)
gpu_pids=$(nvidia-smi pmon -c 1 | tail -n+3 | awk '{print $2}')
gpu_names=$(nvidia-smi pmon -c 1 | tail -n+3 | awk '{print $10}')

# Get GPU memory usage per PID (in MB)
# Create associative array mapping PID to memory usage
declare -A pid_memory
while IFS=, read -r pid mem; do
    # Trim whitespace
    pid=$(echo "$pid" | xargs)
    mem=$(echo "$mem" | xargs)
    pid_memory[$pid]="$mem"
done < <(nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader,nounits)

# Convert to arrays for parallel iteration
readarray -t pid_array <<< "$gpu_pids"
readarray -t name_array <<< "$gpu_names"

# Get all running docker container names
container_names=$($DOCKER_CMD ps --format '{{.Names}}')

# Arrays to store results for table display
declare -a result_pids
declare -a result_containers
declare -a result_cmds
declare -a result_memory

# Iterate over each GPU process PID
for i in "${!pid_array[@]}"; do
    pid="${pid_array[$i]}"
    process_name="${name_array[$i]}"
    
    # Skip empty PIDs (can happen with empty lines)
    if [[ -z "$pid" || "$pid" == "-" ]]; then
        continue
    fi
    
    container_found=""
    
    # Check each docker container to see if it contains this PID
    while IFS= read -r container; do
        # docker top shows processes running in the container
        # Check if our PID is in the container's process list
        if $DOCKER_CMD top "$container" | grep -qw "$pid"; then
            container_found="$container"
            break
        fi
    done <<< "$container_names"
    
    # Store results
    result_pids+=("$pid")
    result_containers+=("${container_found:-N/A}")
    result_cmds+=("$process_name")
    result_memory+=("${pid_memory[$pid]:-N/A}")
done

# Display results in a formatted table
echo "PID       DOCKER_CONTAINER              GPU_MEM_MB  PROCESS_CMD"
echo "--------  ----------------------------  ----------  ------------------"

for i in "${!result_pids[@]}"; do
    printf "%-8s  %-28s  %-10s  %s\n" \
        "${result_pids[$i]}" \
        "${result_containers[$i]}" \
        "${result_memory[$i]}" \
        "${result_cmds[$i]}"
done
