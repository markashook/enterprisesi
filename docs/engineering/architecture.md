# EnterpriseSI Architecture

Purpose: Provide access to inference capabilities for engineering application from centrally-manageable services, enabling wider adoption, minimal friction, limited overhead, and bounded user trust while protecting administrator control and system security.

## System Diagram

```mermaid
flowchart TB
    subgraph Host["Windows Workstation"]
        Local["Local Applications"]
        UserAgent["User Agent"]
        Manager["EnterpriseSI-Manager"]
        Models["Model Store"]
        subgraph WSLC["WSLC environment"]
            WorkloadControl["wslc.exe"]
            subgraph IsolatedNetwork["Isolated EnterpriseSI Network"]
                subgraph ApiGateway["API Gateway container"]
                    Gateway["API gateway"]
                end
                subgraph InferenceRuntime["Inference Runtime container"]
                    Runtime["Inference Runtime"]
                end
            end
        end
    end
    Local <-->|"Default: 127.0.0.1:4000/tcp"| Gateway
    Gateway <-->|"Inference Sessions"| Runtime
    UserAgent <-->|"Named Pipe"| Manager
    Manager <-->|"Management/Monitoring"| WorkloadControl
    Models -->|"Mounted read-only"| Runtime
```

The [Inference Runtime](#inference-runtime) is not directly available to system users.
The [API Gateway](#api-gateway) is exposed on loopback, where local clients may generate and authenticate with API keys. 
The [Manager Service](#manager-service) is exposed via a named pipe to enable [User Agent](#user-agent) clients to send limited management requests to it.
The [User Agent](#user-agent) is a local graphical user and command-line interface for interacting with the [Manager Service](#manager-service).

## Application Management

Use native Windows Service to strictly manage containerized components and utilize Windows Subsystem for Linux Containers ([WSLC](https://learn.microsoft.com/en-us/windows/wsl/wsl-container)) to run managed applications. The primary components are listed here:

### Inference Runtime

[mistral.rs](https://github.com/EricLBuehler/mistral.rs) is deployed inside a Windows Subsystem for Linux Container ([WSLC](https://learn.microsoft.com/en-us/windows/wsl/wsl-container)) by the Manager Service and provided network access only to an internal, isolated container network. Connectivity to external networks is restricted to maintain isolation and security, and only the [API Gateway](#api-gateway) should share network access to its container network in order to route approved traffic to it.

### API Gateway

[LiteLLM](https://github.com/BerriAI/litellm) is deployed inside a WSLC container and provided access to the Inference Runtime internal network as well as to the host adapter. By default the API Gateway is bound to the loopback adapter at `127.0.0.1:4000`. It is tasked with inspecting session content and routing approved content between the [Inference Runtime](#inference-runtime) on the internal network and content users on the host system. The [Manager Service](#manager-service) monitors the [API Gateway](#api-gateway), provides authentication data to it, and configures it on startup to enforce policies that decide which content is allowed and what events and information is sent to the System logging facilities.

### Manager Service

The [Manager Service](#manager-service) is a custom native Windows service responsible for managing and monitoring EnterpriseSI WSLC workloads, proxying the host machine's authentication and auditing facilities for the [API Gateway](#api-gateway), and enabling limited local management capabilities. Its user-commanded capabilities are exposed through an authenticated named-pipe interface and enable authorized users to perform specific commands such as restarting components or temporarily stopping them to reset hung services or temporarily recover system resources, respectively. The [Manager Service](#manager-service) restores the WSLC workloads to their expected state after reboot to limit cross-user impacts and reports status and events through the system logging facilities.

### User Agent

The User Agent is a local client application that interacts with the [Manager Service](#manager-service) via a named pipe interface. It allows authorized users to issue management commands, such as restarting or stopping components, and to retrieve status information from the Manager Service.

### Model Store

The [Model Store](#model-store) is a folder on the deployment host that is mounted by the [Manager Service](#manager-service) into the [Inference Runtime's](#inference-runtime) environment. It contains approved SafeTensors checkpoints and their associated metadata, helping to ensure that only authorized models are loaded and executed by the [Inference Runtime](#inference-runtime). The filesystem Access Control List (ACL) permissions on the [Model Store](#model-store) folder help System Administrators enforce model use policies and provides a common location for other system components to help manage the deployment of model weights and inference settings.

## Deployment

The primary means of deployment utilizes Microsoft Enteprise Configuration Manager ([MECM](https://go.microsoft.com/fwlink/?linkid=2273315)) to manage the installation, repair, and/or removal of the EnterpriseSI components on target workstations. Alternatively, manual installation scripts and package configurations can be used for environments where MECM is not available or suitable. Once components are deployed to the workstation, the Manager Service ensures that the WSLC workloads are correctly initialized and maintained according to the defined runtime policies and utilzes the systems logging facilities to report status and events.