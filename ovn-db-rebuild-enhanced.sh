#!/bin/bash

#====================================================================
# Enhanced OVN Database Rebuild Script
#====================================================================
# This script rebuilds OVN databases on OpenShift nodes by:
# 1. Removing existing OVN database files
# 2. Restarting OVS services
# 3. Deleting and waiting for OVN pods to be recreated
#
# Usage:
#   ./ovn-db-rebuild-enhanced.sh -s <single-node>
#   ./ovn-db-rebuild-enhanced.sh -f <nodes-file>
#
# Options:
#   -s <node-name>    : Run on a single OpenShift node
#   -f <file-path>    : Run on multiple nodes listed in file (one per line)
#   -h                : Show this help message
#====================================================================

# Color codes for better output visibility
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to display usage information
show_usage() {
    echo -e "${BLUE}Usage:${NC}"
    echo "  $0 -s <node-name>    # Run on single node"
    echo "  $0 -f <nodes-file>   # Run on nodes from file"
    echo "  $0 -h                # Show this help"
    echo ""
    echo -e "${BLUE}Examples:${NC}"
    echo "  $0 -s worker-node-1"
    echo "  $0 -f /path/to/nodes.txt"
    echo ""
    echo -e "${BLUE}Node file format:${NC}"
    echo "  One node name per line, e.g.:"
    echo "  worker-node-1"
    echo "  worker-node-2"
    echo "  master-node-1"
}

# Function to log messages with timestamp
log_message() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')

    case $level in
        "INFO")
            echo -e "${GREEN}[INFO]${NC} ${timestamp} - $message"
            ;;
        "WARN")
            echo -e "${YELLOW}[WARN]${NC} ${timestamp} - $message"
            ;;
        "ERROR")
            echo -e "${RED}[ERROR]${NC} ${timestamp} - $message"
            ;;
        "DEBUG")
            echo -e "${BLUE}[DEBUG]${NC} ${timestamp} - $message"
            ;;
    esac
}

# Function to check if required tools are available
check_prerequisites() {
    log_message "INFO" "Checking prerequisites..."

    if ! command -v oc &> /dev/null; then
        log_message "ERROR" "OpenShift CLI (oc) is not installed or not in PATH"
        return 1
    fi

    # Check if we're logged into OpenShift
    if ! oc whoami &> /dev/null; then
        log_message "ERROR" "Not logged into OpenShift cluster. Please run 'oc login' first"
        return 1
    fi

    log_message "INFO" "Prerequisites check passed"
    return 0
}

# Function to validate node exists in cluster
validate_node() {
    local node_name=$1

    if ! oc get node "$node_name" &> /dev/null; then
        log_message "ERROR" "Node '$node_name' not found in cluster"
        return 1
    fi

    log_message "INFO" "Node '$node_name' validated successfully"
    return 0
}

# Function to rebuild OVN database on a single node
rebuild_ovn_on_node() {
    local node_name=$1

    log_message "INFO" "Starting OVN database rebuild on node: $node_name"

    # Step 1: Validate the node exists
    if ! validate_node "$node_name"; then
        return 1
    fi

    # Step 2: Remove OVN database files and restart services
    log_message "INFO" "Removing OVN database files and restarting services on $node_name"
    if ! oc debug node/"${node_name}" -- chroot /host /bin/bash -c 'rm -f /var/lib/ovn-ic/etc/ovn*.db ; systemctl restart ovs-vswitchd ovsdb-server'; then
        log_message "ERROR" "Failed to remove OVN databases or restart services on $node_name"
        return 1
    fi

    # Step 3: Delete OVN pods on the node
    log_message "INFO" "Deleting OVN pods on node $node_name"
    if ! oc -n openshift-ovn-kubernetes delete pod -l app=ovnkube-node --field-selector=spec.nodeName="${node_name}" --wait=true; then
        log_message "ERROR" "Failed to delete OVN pods on $node_name"
        return 1
    fi

    # Step 4: Wait for pods to be ready
    log_message "INFO" "Waiting for OVN pods to be ready on $node_name (timeout: 10 minutes)"
    if ! oc wait pod --for=condition=ContainersReady --timeout=600s -n openshift-ovn-kubernetes -l app=ovnkube-node --field-selector=spec.nodeName="${node_name}"; then
        log_message "ERROR" "Timeout waiting for OVN pods to be ready on $node_name"
        return 1
    fi

    log_message "INFO" "OVN database rebuild completed successfully on node: $node_name"
    return 0
}

# Function to process multiple nodes from file
process_nodes_from_file() {
    local nodes_file=$1
    local failed_nodes=()
    local successful_nodes=()
    local total_nodes=0

    log_message "INFO" "Processing nodes from file: $nodes_file"

    # Check if file exists and is readable
    if [[ ! -f "$nodes_file" ]]; then
        log_message "ERROR" "Nodes file '$nodes_file' not found"
        return 1
    fi

    if [[ ! -r "$nodes_file" ]]; then
        log_message "ERROR" "Nodes file '$nodes_file' is not readable"
        return 1
    fi

    # Read nodes from file and process each one
    while IFS= read -r node_name || [[ -n "$node_name" ]]; do
        # Skip empty lines and comments
        [[ -z "$node_name" || "$node_name" =~ ^[[:space:]]*# ]] && continue

        # Trim whitespace
        node_name=$(echo "$node_name" | xargs)
        [[ -z "$node_name" ]] && continue

        ((total_nodes++))
        log_message "INFO" "Processing node $total_nodes: $node_name"

        if rebuild_ovn_on_node "$node_name"; then
            successful_nodes+=("$node_name")
            log_message "INFO" "Node $node_name completed successfully"
        else
            failed_nodes+=("$node_name")
            log_message "ERROR" "Node $node_name failed"
        fi

        echo "" # Add spacing between nodes
    done < "$nodes_file"

    # Summary report
    echo ""
    log_message "INFO" "=== SUMMARY REPORT ==="
    log_message "INFO" "Total nodes processed: $total_nodes"
    log_message "INFO" "Successful nodes: ${#successful_nodes[@]}"
    log_message "INFO" "Failed nodes: ${#failed_nodes[@]}"

    if [[ ${#successful_nodes[@]} -gt 0 ]]; then
        echo -e "${GREEN}Successful nodes:${NC}"
        printf '  %s\n' "${successful_nodes[@]}"
    fi

    if [[ ${#failed_nodes[@]} -gt 0 ]]; then
        echo -e "${RED}Failed nodes:${NC}"
        printf '  %s\n' "${failed_nodes[@]}"
        return 1
    fi

    return 0
}

# Function to confirm action with user
confirm_action() {
    local action_description=$1

    echo -e "${YELLOW}WARNING: This operation will:${NC}"
    echo "  1. Remove OVN database files"
    echo "  2. Restart OVS services"
    echo "  3. Delete and recreate OVN pods"
    echo ""
    echo -e "${YELLOW}Action: $action_description${NC}"
    echo ""

    read -p "Are you sure you want to proceed? (yes/no): " -r response
    case $response in
        [Yy][Ee][Ss])
            return 0
            ;;
        *)
            log_message "INFO" "Operation cancelled by user"
            return 1
            ;;
    esac
}

# Main execution function
main() {
    local mode=""
    local target=""

    # Parse command line arguments
    while getopts ":s:f:h" opt; do
        case $opt in
            s)
                mode="single"
                target="$OPTARG"
                ;;
            f)
                mode="file"
                target="$OPTARG"
                ;;
            h)
                show_usage
                exit 0
                ;;
            \?)
                log_message "ERROR" "Invalid option: -$OPTARG"
                show_usage
                exit 1
                ;;
            :)
                log_message "ERROR" "Option -$OPTARG requires an argument"
                show_usage
                exit 1
                ;;
        esac
    done

    # Check if mode was specified
    if [[ -z "$mode" ]]; then
        log_message "ERROR" "No mode specified. Use -s for single node or -f for multiple nodes"
        show_usage
        exit 1
    fi

    # Check prerequisites
    if ! check_prerequisites; then
        exit 1
    fi

    # Execute based on mode
    case $mode in
        "single")
            if ! confirm_action "Rebuild OVN database on single node: $target"; then
                exit 1
            fi

            log_message "INFO" "Starting single node operation"
            if rebuild_ovn_on_node "$target"; then
                log_message "INFO" "Single node operation completed successfully"
                exit 0
            else
                log_message "ERROR" "Single node operation failed"
                exit 1
            fi
            ;;
        "file")
            if ! confirm_action "Rebuild OVN database on all nodes listed in: $target"; then
                exit 1
            fi

            log_message "INFO" "Starting multi-node operation"
            if process_nodes_from_file "$target"; then
                log_message "INFO" "Multi-node operation completed successfully"
                exit 0
            else
                log_message "ERROR" "Multi-node operation completed with failures"
                exit 1
            fi
            ;;
    esac
}

# Script entry point
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi