# GPU Docker Monitor

A simple bash script that maps GPU processes to their Docker containers, showing which containers are using GPU resources.

## Features

- Maps GPU process PIDs to their Docker container names
- Shows GPU memory usage per process
- Automatically detects whether sudo is needed for Docker commands
- Clean tabular output for easy reading

## Requirements

- `nvidia-smi` (NVIDIA GPU drivers)
- `docker` or `sudo docker` access
- `bash` shell

## Usage

Simply run the script:

```bash
./gpu_docker_monitor.sh
```

Example output:
```
PID       DOCKER_CONTAINER              GPU_MEM_MB  PROCESS_CMD
--------  ----------------------------  ----------  ------------------
12345     ml-training-container         8192        python
67890     inference-service             4096        pytorch
```

## How It Works

The script:
1. Uses `nvidia-smi pmon` to get GPU process information
2. Uses `nvidia-smi --query-compute-apps` to get memory usage per process
3. Checks each running Docker container to find which one contains each GPU process
4. Displays results in a formatted table

## License

This project is licensed under the AGPLv3 license.

## Development

This tool was developed with assistance from [aider.chat](https://github.com/Aider-AI/aider/).
