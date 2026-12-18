pipeline {
    agent any

    environment {
        KUBERNETES_SERVER = 'https://kubernetes:6443'
        APP_NAME = 'myapp'
        SOURCE_CONFIGMAP = 'myapp-source'
    }

    stages {
        stage('Build') {
            steps {
                sh '''
                    node --version
                    npm ci
                '''
            }
        }

        stage('Unit test') {
            steps {
                sh 'npm test'
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                sh '''
                    set -eu
                    kubectl cluster-info
                    actual_server="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
                    if [ "$actual_server" != "$KUBERNETES_SERVER" ]; then
                        echo "Kubernetes context must target $KUBERNETES_SERVER (found: $actual_server)" >&2
                        exit 1
                    fi

                    kubectl create configmap "$SOURCE_CONFIGMAP" \
                        --from-file=index.js \
                        --from-file=package.json \
                        --from-file=package-lock.json \
                        --dry-run=client -o yaml | kubectl apply -f -
                    kubectl apply -f k8s/app.yaml
                    kubectl rollout restart "deployment/$APP_NAME"
                    kubectl rollout status "deployment/$APP_NAME" --timeout=180s
                    ready_replicas="$(kubectl get deployment "$APP_NAME" -o jsonpath='{.status.readyReplicas}')"
                    if [ "${ready_replicas:-0}" -lt 1 ]; then
                        echo "Deployment has fewer than one ready replica" >&2
                        exit 1
                    fi

                    kubectl port-forward "service/$APP_NAME" 18444:80 >/tmp/myapp-port-forward.log 2>&1 &
                    port_forward_pid=$!
                    trap 'kill "$port_forward_pid" 2>/dev/null || true' EXIT
                    for attempt in $(seq 1 30); do
                        if curl --fail --silent http://127.0.0.1:18444/; then
                            echo
                            exit 0
                        fi
                        sleep 2
                    done
                    cat /tmp/myapp-port-forward.log
                    echo "Service did not route to the app" >&2
                    exit 1
                '''
            }
        }
    }
}
