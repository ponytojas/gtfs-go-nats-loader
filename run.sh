#!/bin/bash

# GTFS Loader Docker Runner Script
# This script builds and runs the GTFS loader with environment variables from .env file

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
IMAGE_NAME="gtfs-loader"
CONTAINER_NAME="gtfs-loader"
ENV_FILE=".env"

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check if Docker is running
check_docker() {
    if ! docker info >/dev/null 2>&1; then
        print_error "Docker is not running. Please start Docker and try again."
        exit 1
    fi
    print_success "Docker is running"
}

# Function to check if .env file exists
check_env_file() {
    if [[ ! -f "$ENV_FILE" ]]; then
        print_warning ".env file not found. Creating a template..."
        create_env_template
    else
        print_success ".env file found"
    fi
}

# Function to create .env template
create_env_template() {
    cat > "$ENV_FILE" << 'EOF'
# NATS Configuration
NATS_URL=nats://localhost:4222
NATS_SUBJECT=gtfs.load
# NATS_USER=
# NATS_PASS=
# NATS_TOKEN=

# GTFS Importer Configuration
GTFS_IMPORTER_IMAGE=ghcr.io/mobidata-bw/postgis-gtfs-importer:v4

# PostgreSQL Configuration
PGHOST=localhost
PGPORT=5432
PGUSER=postgres
# PGPASSWORD=
# PGDATABASE=
PGSSLMODE=prefer
EOF
    
    print_success "Created .env template file"
    print_warning "Please edit the .env file with your actual configuration before running again"
    print_status "Opening .env file for editing..."
    
    # Try to open with common editors
    if command -v code >/dev/null 2>&1; then
        code "$ENV_FILE"
    elif command -v nano >/dev/null 2>&1; then
        nano "$ENV_FILE"
    elif command -v vim >/dev/null 2>&1; then
        vim "$ENV_FILE"
    else
        print_status "Please edit $ENV_FILE manually"
    fi
    exit 0
}

# Function to build Docker image
build_image() {
    print_status "Building Docker image: $IMAGE_NAME"
    
    if docker build -t "$IMAGE_NAME" .; then
        print_success "Docker image built successfully"
    else
        print_error "Failed to build Docker image"
        exit 1
    fi
}

# Function to stop and remove existing container
cleanup_container() {
    if docker ps -a --format 'table {{.Names}}' | grep -q "^$CONTAINER_NAME$"; then
        print_status "Stopping and removing existing container: $CONTAINER_NAME"
        docker stop "$CONTAINER_NAME" >/dev/null 2>&1 || true
        docker rm "$CONTAINER_NAME" >/dev/null 2>&1 || true
        print_success "Existing container removed"
    fi
}

# Function to run the container
run_container() {
    print_status "Running container: $CONTAINER_NAME"

    # Ensure network exists (create once)
    if ! docker network inspect gtfs-network >/dev/null 2>&1; then
        print_status "Creating Docker network: gtfs-network"
        docker network create gtfs-network >/dev/null
    fi

    # Get the GID of the host docker socket (Linux: stat -c; macOS: stat -f)
    if [[ -S /var/run/docker.sock ]]; then
        DOCKER_SOCK_GID="$(stat -c %g /var/run/docker.sock 2>/dev/null || stat -f %g /var/run/docker.sock)"
        print_status "Host docker.sock gid: ${DOCKER_SOCK_GID}"
    else
        print_warning "Docker socket not found; the app will not be able to launch containers."
        DOCKER_SOCK_GID=""
    fi

    print_status "Running container: $CONTAINER_NAME"

    if docker run -d \
        --name "$CONTAINER_NAME" \
        --network gtfs-network \
        -v /var/run/docker.sock:/var/run/docker.sock \
        -e DOCKER_HOST=unix:///var/run/docker.sock \
        -v "$(pwd)/$ENV_FILE:/app/.env:ro" \
        --add-host=host.docker.internal:host-gateway \
        ${DOCKER_SOCK_GID:+--group-add "$DOCKER_SOCK_GID"} \
        --restart unless-stopped \
        "$IMAGE_NAME"; then
        print_success "Container started successfully"
        print_status "Container name: $CONTAINER_NAME"
        print_status "To view logs: docker logs -f $CONTAINER_NAME"
        print_status "To stop: docker stop $CONTAINER_NAME"
    else
        print_error "Failed to start container"
        exit 1
    fi
}

# Function to show container status
show_status() {
    print_status "Container status:"
    docker ps --filter "name=$CONTAINER_NAME" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
    
    echo ""
    print_status "Recent logs:"
    docker logs --tail 20 "$CONTAINER_NAME" 2>/dev/null || print_warning "No logs available yet"
}

# Function to show help
show_help() {
    echo "GTFS Loader Docker Runner"
    echo ""
    echo "Usage: $0 [COMMAND]"
    echo ""
    echo "Commands:"
    echo "  run       Build and run the container (default)"
    echo "  build     Build the Docker image only"
    echo "  start     Start existing container"
    echo "  stop      Stop running container"
    echo "  restart   Restart the container"
    echo "  logs      Show container logs"
    echo "  status    Show container status"
    echo "  cleanup   Stop and remove container"
    echo "  help      Show this help message"
    echo ""
    echo "Environment file: $ENV_FILE"
    echo "Container name: $CONTAINER_NAME"
    echo "Image name: $IMAGE_NAME"
}

# Main script logic
main() {
    local command="${1:-run}"
    
    case "$command" in
        "run")
            print_status "Starting GTFS Loader deployment..."
            check_docker
            check_env_file
            cleanup_container
            build_image
            run_container
            show_status
            ;;
        "build")
            check_docker
            build_image
            ;;
        "start")
            check_docker
            if docker start "$CONTAINER_NAME" >/dev/null 2>&1; then
                print_success "Container started"
                show_status
            else
                print_error "Failed to start container. Use 'run' command to create it first."
            fi
            ;;
        "stop")
            check_docker
            if docker stop "$CONTAINER_NAME" >/dev/null 2>&1; then
                print_success "Container stopped"
            else
                print_error "Failed to stop container or container not running"
            fi
            ;;
        "restart")
            check_docker
            if docker restart "$CONTAINER_NAME" >/dev/null 2>&1; then
                print_success "Container restarted"
                show_status
            else
                print_error "Failed to restart container"
            fi
            ;;
        "logs")
            check_docker
            print_status "Showing logs for $CONTAINER_NAME (press Ctrl+C to exit):"
            docker logs -f "$CONTAINER_NAME" 2>/dev/null || print_error "Container not found or not running"
            ;;
        "status")
            check_docker
            show_status
            ;;
        "cleanup")
            check_docker
            cleanup_container
            print_success "Container cleaned up"
            ;;
        "help"|"-h"|"--help")
            show_help
            ;;
        *)
            print_error "Unknown command: $command"
            show_help
            exit 1
            ;;
    esac
}

# Run main function with all arguments
main "$@"
