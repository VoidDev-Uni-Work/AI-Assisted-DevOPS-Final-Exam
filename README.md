# Node.js Kubernetes deployment

This repository contains a small Express app, a Node.js unit test, and a Jenkins
pipeline that deploys the app to Kubernetes.

## Jenkins

Create a Pipeline job that checks out this repository and runs the `Jenkinsfile`.
The Jenkins agent must have Node.js/npm and `kubectl` installed. Configure its
default Kubernetes context to use `https://kubernetes:6443` and provide working
cluster credentials. The pipeline runs `npm ci` and `npm test` before deployment.

## Deployment

The pipeline updates the `myapp-source` ConfigMap, applies the Kubernetes
Deployment and Service, waits for at least one ready replica, then verifies the
Service route using `kubectl port-forward`. The Deployment uses selector
`app: myapp` and Node.js 24. It copies the app from the ConfigMap into a writable
volume and installs its locked production dependencies before starting.

Run the app locally with `npm start`; run tests with `npm test`.
