# Node.js Kubernetes deployment

This repository contains a small Express app, a Node.js unit test, and a Jenkins
pipeline that deploys the app to Kubernetes.

## Jenkins

Create a Pipeline job that checks out this repository and runs the `Jenkinsfile`.
The Jenkins agent needs `curl`, `tar`, `sha256sum`, and `kubectl`; the pipeline
downloads the latest Node.js 24 Linux binary from the official distribution and
verifies its checksum. Add a Jenkins **Secret file** credential with ID
`iximiuz-kubeconfig`; its kubeconfig must contain working cluster credentials
and target `https://kubernetes:6443`. The pipeline accepts a selected context,
or selects the only context when the kubeconfig contains exactly one. It runs
`npm ci` and `npm test` before deployment, then uses that credential for
Kubernetes access.

## Deployment

The pipeline updates the `myapp-source` ConfigMap, applies the Kubernetes
Deployment and Service, waits for at least one ready replica, then verifies the
Service route using `kubectl port-forward`. The Deployment uses selector
`app: myapp` and Node.js 24. It copies the app from the ConfigMap into a writable
volume and installs its locked production dependencies before starting.

Run the app locally with `npm start`; run tests with `npm test`.
