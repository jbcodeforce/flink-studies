# Deploying a set of services to Kubernetes

This folder contains Kubernetes deployment configurations for various components used in Flink development and operations using Open Source Apache Flink or Confluent Plaform (Kafka and Flink).

The Makefile in this folder defines commands for Colima, minio, certificat manager. 

## Core Components

### Apache Flink
- **OSS Flink** (`flink-oss/`): Standard Flink deployment including JobManager, TaskManager, and operator
- **Confluent Flink** (`cp-flink/`): Confluent Cloud managed Flink with S3/MinIO support

### Storage and Data
- **MinIO** (`MinIO/`): S3-compatible object storage for state backends and checkpoints
- **Confluent Kafka** (`cfk/`): Kafka cluster deployment with Kraft, Connect, Control Center, schema registry and monitoring
- **Confluent Manager for Flink** (`cmf/`): Environment, Compute pool and a sample Flink application configurations

## Supporting Services

### Security and Access
- **Keycloak** (`keycloak/`): Identity and access management
- **NGINX** (`nginx/`): Web server and ingress controller
- **K8s Dashboard** (`k8s-dashboard/`): Kubernetes web UI for cluster management

## Development Tools
- `start_colima.sh`: Local Kubernetes cluster setup using Colima
- `check_env.sh`: Environment validation script

Each component directory contains its own README or documentation with specific setup instructions.

## Starting from a brand new collima VM or orbstack

Here are the getting started:
1. [Optional] Delete previous default VM: `colima delete default` or `orb delete k8s`
1. Start a new default VM using colima: 
    ```sh
    COLIMA_PROFILE=j9r ./start_colima.sh start
    ``` 
    -> The created ns are `default, kube-node-lease, kube-public, kube-system`

1. Potential failures:
    * k3s created its API server certificate when the VM had address 192.168.5.3. The cert is valid for 10.43.0.1, 127.0.0.1 and 192.168.5.3. The VM now holds 192.168.5.1 on eth0, so the k3s agent connects to its own API at wss://192.168.5.1:60008. TLS verification fails and it retries every second, so the node never becomes ready. This looks like a DHCP address change inside the VM between k3s's first certificate generation and the later start. The following regenerates the certificate for the VM's current address
    ```sh
    colima kubernetes reset --profile j9r
    ```
1. Deploy `minio-dev` and `cert-manager` namespaces, the cert-manager CRDs, RBAC, deployments and webhooks, and a MinIO pod, service and S3 credentials secret.: 
    ```sh
    make deploy
    ```

    Creating the pods doesn't mean they are running yet. cert-manager takes a minute or so before its webhook accepts requests
1. Update the version of each manifest. [Supported version](https://docs.confluent.io/platform/current/installation/versions-interoperability.html)
    ```sh
    ./update-confluent-versions.sh 8.4.1
    ```

1. Deploy Confluent Platform with the CFK operator. It will take few minutes to get all pods up and running
    ```sh
    cd cfk
    make deploy
    kubectl get pods -w
    ```

1. Deploy Confluent Manager for Flink. As the deployment of the operator implies to reference namespace where applications may be deployed, modify the Makefile to change the variable: NS_LIST
    ```sh
    # Create the needed namespace
    kubectl create ns j9rdemo
    # within cmf folder
    cd cmf
    make deploy
    ```

## Upgrading to new version

Use the ./update-confluent-versions.sh 

```sh
# CFK
./update-confluent-versions.sh 8.4.1
# CMF 
./update-confluent-versions.sh --flink-version 2.5.0 
# Console
./update-confluent-versions.sh --c3-version 2.7.0
```

Then reapply the yml.

### Open Source Flink