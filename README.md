# OVN Database Rebuild Script

Enhanced version of the original `test-ovn-db-rebuild.sh` script with improved user experience, error handling, and multiple execution modes.

## Overview

This script rebuilds OVN (Open Virtual Network) databases on OpenShift nodes by:
1. Removing existing OVN database files (`/var/lib/ovn-ic/etc/ovn*.db`)
2. Restarting OVS services (`ovs-vswitchd` and `ovsdb-server`)
3. Deleting OVN pods to trigger recreation
4. Waiting for pods to become ready

## Features

- **Two execution modes**: Single node or multiple nodes from file
- **Comprehensive error handling**: Validates prerequisites, nodes, and operations
- **User-friendly interface**: Colored output, progress logging, and confirmation prompts
- **Robust validation**: Checks OpenShift connectivity and node existence
- **Detailed reporting**: Summary of successful and failed operations

## Prerequisites

- OpenShift CLI (`oc`) installed and in PATH
- Logged into OpenShift cluster (`oc login`)
- Appropriate permissions to debug nodes and manage pods in `openshift-ovn-kubernetes` namespace

## Usage

### Single Node Mode

Rebuild OVN database on a single node:

```bash
./ovn-db-rebuild-enhanced.sh -s <node-name>
```

**Example:**
```bash
./ovn-db-rebuild-enhanced.sh -s worker-node-1
```

### Multiple Nodes Mode

Rebuild OVN database on multiple nodes listed in a file:

```bash
./ovn-db-rebuild-enhanced.sh -f <nodes-file>
```

**Example:**
```bash
./ovn-db-rebuild-enhanced.sh -f nodes.txt
```

### Help

Display usage information:

```bash
./ovn-db-rebuild-enhanced.sh -h
```

## Node File Format

The nodes file should contain one node name per line:

```
worker-node-1
worker-node-2
worker-node-3
master-node-1
master-node-2
```

- Lines starting with `#` are treated as comments and ignored
- Empty lines are ignored
- Leading/trailing whitespace is automatically trimmed

## Safety Features

- **Confirmation prompt**: Asks for user confirmation before executing operations
- **Node validation**: Verifies each node exists in the cluster before processing
- **Prerequisite checks**: Ensures `oc` is available and user is logged in
- **Timeout protection**: 10-minute timeout for pod readiness
- **Error tracking**: Comprehensive logging and error reporting

## Output

The script provides colored, timestamped output:

- **🟢 INFO**: General information and progress updates
- **🟡 WARN**: Warnings and important notices
- **🔴 ERROR**: Errors and failures
- **🔵 DEBUG**: Debug information

### Example Output

```
[INFO] 2024-01-15 10:30:15 - Checking prerequisites...
[INFO] 2024-01-15 10:30:16 - Prerequisites check passed
[INFO] 2024-01-15 10:30:16 - Starting OVN database rebuild on node: worker-node-1
[INFO] 2024-01-15 10:30:17 - Node 'worker-node-1' validated successfully
[INFO] 2024-01-15 10:30:17 - Removing OVN database files and restarting services on worker-node-1
[INFO] 2024-01-15 10:30:25 - Deleting OVN pods on node worker-node-1
[INFO] 2024-01-15 10:30:30 - Waiting for OVN pods to be ready on worker-node-1 (timeout: 10 minutes)
[INFO] 2024-01-15 10:31:45 - OVN database rebuild completed successfully on node: worker-node-1
```

## Exit Codes

- `0`: Success
- `1`: Error (prerequisites failed, node validation failed, operation failed, etc.)

## Files

- `ovn-db-rebuild-enhanced.sh`: Main enhanced script
- `example-nodes.txt`: Example nodes file format
- `test-ovn-db-rebuild.sh`: Original script (for reference)
- `README.md`: This documentation

## Troubleshooting

### Common Issues

1. **"oc command not found"**
   - Install OpenShift CLI
   - Ensure `oc` is in your PATH

2. **"Not logged into OpenShift cluster"**
   - Run `oc login <cluster-url>` with appropriate credentials

3. **"Node not found in cluster"**
   - Verify node name spelling: `oc get nodes`
   - Ensure node is part of the cluster

4. **"Timeout waiting for pods"**
   - Check cluster resources and health
   - Investigate pod logs: `oc logs -n openshift-ovn-kubernetes <pod-name>`

5. **Permission denied errors**
   - Ensure you have cluster-admin or equivalent permissions
   - Check RBAC policies for node debugging and pod management

### Debug Mode

For additional debugging, you can modify the script to enable bash debug mode:

```bash
# Add at the top of the script
set -x
```

## Contributing

When modifying this script:
1. Test thoroughly in a non-production environment
2. Maintain backward compatibility when possible
3. Update documentation for any new features
4. Follow bash best practices for error handling and validation

## License

This script is provided as-is for operational use in OpenShift environments.