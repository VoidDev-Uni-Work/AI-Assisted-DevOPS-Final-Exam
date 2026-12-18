# Node.js Kubernetes deployment

This repository contains a small Express app, a Node.js unit test, and a Jenkins
pipeline that deploys the app to a systemd target VM, a Docker VM, and Kubernetes.

## Jenkins

Create a Pipeline job that checks out this repository and runs the `Jenkinsfile`.
The Jenkins agent needs `curl`, `tar`, `sha256sum`, and `kubectl`; the pipeline
downloads the latest Node.js 24 Linux binary from the official distribution and
verifies its checksum. Add a Jenkins **Secret file** credential with ID
`iximiuz-kubeconfig`; its kubeconfig must contain working cluster credentials
and target `https://kubernetes:6443`. The pipeline accepts a selected context,
or selects the only context when the kubeconfig contains exactly one.

Add two Jenkins **SSH Username with private key** credentials:

- `iximiuz-target-ssh`: SSH access to host `target`; its user needs passwordless
  `sudo` for systemd and installation under `/opt/myapp`.
- `iximiuz-docker-ssh`: SSH access to host `docker`; its user needs permission
  to run Docker commands.

The Jenkins agent must resolve and reach `target`, `docker`, and `kubernetes`.
Node.js and npm must already be installed on `target`; the Docker VM needs
Docker. Run the app on the target VM with a systemd unit, build and run the
container on the Docker VM, then apply the Kubernetes Deployment and Service.
The pipeline runs `npm ci` and `npm test` before these deployment stages.

## Deployment

The pipeline updates the `myapp-source` ConfigMap, applies the Kubernetes
Deployment and Service, waits for at least one ready replica, then verifies the
Service route using `kubectl port-forward`. The Deployment and Service use
selector `app: myapp`; the pipeline also verifies both VM deployments over HTTP.
The Kubernetes workload uses Node.js 24, copies the app from the ConfigMap into
a writable volume, and installs its locked production dependencies before
starting.

Run the app locally with `npm start`; run tests with `npm test`.
