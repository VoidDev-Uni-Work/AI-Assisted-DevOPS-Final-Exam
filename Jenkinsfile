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
                    set -eu
                    case "$(uname -m)" in
                        x86_64) node_arch=x64 ;;
                        aarch64|arm64) node_arch=arm64 ;;
                        *)
                            echo "Unsupported Jenkins agent architecture: $(uname -m)" >&2
                            exit 1
                            ;;
                    esac

                    node_dir="$WORKSPACE/.tools/node24"
                    download_dir="$(mktemp -d)"
                    trap 'rm -rf "$download_dir"' EXIT
                    curl --fail --silent --show-error --location \
                        https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt \
                        -o "$download_dir/SHASUMS256.txt"
                    archive="$(awk -v arch="$node_arch" '$2 ~ ("linux-" arch "\\.tar\\.xz$") { print $2; exit }' "$download_dir/SHASUMS256.txt")"
                    if [ -z "$archive" ]; then
                        echo "Could not find a Node.js 24 archive for linux-$node_arch" >&2
                        exit 1
                    fi
                    checksum="$(awk -v archive="$archive" '$2 == archive { print $1; exit }' "$download_dir/SHASUMS256.txt")"
                    curl --fail --silent --show-error --location \
                        "https://nodejs.org/dist/latest-v24.x/$archive" \
                        -o "$download_dir/$archive"
                    printf '%s  %s\\n' "$checksum" "$download_dir/$archive" | sha256sum --check -
                    mkdir -p "$node_dir"
                    tar -xJf "$download_dir/$archive" --strip-components=1 -C "$node_dir"
                '''
                withEnv(["PATH+NODE24=${env.WORKSPACE}/.tools/node24/bin"]) {
                    sh 'node --version && npm ci'
                }
            }
        }

        stage('Unit test') {
            steps {
                withEnv(["PATH+NODE24=${env.WORKSPACE}/.tools/node24/bin"]) {
                    sh 'npm test'
                }
            }
        }

        stage('Deploy to target (systemd)') {
            steps {
                withCredentials([sshUserPrivateKey(
                    credentialsId: 'iximiuz-target-ssh',
                    keyFileVariable: 'SSH_KEY',
                    usernameVariable: 'SSH_USER'
                )]) {
                    sh '''
                        set -eu
                        deploy_dir="/tmp/myapp-deploy-$BUILD_NUMBER"
                        ssh_target() {
                            ssh -i "$SSH_KEY" -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
                                "$SSH_USER@target" "$1"
                        }

                        ssh_target "mkdir -p '$deploy_dir'"
                        scp -i "$SSH_KEY" -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
                            index.js package.json package-lock.json systemd/myapp.service \
                            "$SSH_USER@target:$deploy_dir/"
                        ssh_target "set -eu
                            command -v node
                            command -v npm
                            sudo -n install -d /opt/myapp
                            sudo -n install -m 0644 '$deploy_dir/index.js' /opt/myapp/index.js
                            sudo -n install -m 0644 '$deploy_dir/package.json' /opt/myapp/package.json
                            sudo -n install -m 0644 '$deploy_dir/package-lock.json' /opt/myapp/package-lock.json
                            sudo -n npm ci --omit=dev --prefix /opt/myapp
                            sudo -n install -m 0644 '$deploy_dir/myapp.service' /etc/systemd/system/myapp.service
                            sudo -n systemctl daemon-reload
                            sudo -n systemctl enable myapp
                            sudo -n systemctl restart myapp
                            sudo -n systemctl is-active --quiet myapp
                            rm -rf '$deploy_dir'"

                        curl --fail --silent --show-error --retry 30 --retry-connrefused \
                            --retry-delay 2 http://target:4444/
                    '''
                }
            }
        }

        stage('Deploy to Docker VM') {
            steps {
                withCredentials([sshUserPrivateKey(
                    credentialsId: 'iximiuz-docker-ssh',
                    keyFileVariable: 'SSH_KEY',
                    usernameVariable: 'SSH_USER'
                )]) {
                    sh '''
                        set -eu
                        deploy_dir="/tmp/myapp-docker-$BUILD_NUMBER"
                        ssh_docker() {
                            ssh -i "$SSH_KEY" -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
                                "$SSH_USER@docker" "$1"
                        }

                        ssh_docker "mkdir -p '$deploy_dir'"
                        scp -i "$SSH_KEY" -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
                            Dockerfile index.js package.json package-lock.json \
                            "$SSH_USER@docker:$deploy_dir/"
                        ssh_docker "set -eu
                            docker build -t myapp:$BUILD_NUMBER '$deploy_dir'
                            if docker container inspect myapp >/dev/null 2>&1; then
                                docker rm -f myapp
                            fi
                            docker run -d --name myapp --restart unless-stopped -p 4444:4444 myapp:$BUILD_NUMBER
                            rm -rf '$deploy_dir'"

                        curl --fail --silent --show-error --retry 30 --retry-connrefused \
                            --retry-delay 2 http://docker:4444/
                    '''
                }
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                withCredentials([file(credentialsId: 'iximiuz-kubeconfig', variable: 'KUBECONFIG')]) {
                    sh '''
                        set -eu

                        kubeconfig_copy="$(mktemp)"
                        cp "$KUBECONFIG" "$kubeconfig_copy"
                        chmod 600 "$kubeconfig_copy"
                        export KUBECONFIG="$kubeconfig_copy"
                        trap 'rm -f "$kubeconfig_copy"' EXIT

                        if ! current_context="$(kubectl config current-context 2>/dev/null)" || [ -z "$current_context" ]; then
                            available_contexts="$(kubectl config get-contexts -o name)"
                            current_context="$(printf '%s\\n' "$available_contexts" | sed -n '1p')"
                            extra_context="$(printf '%s\\n' "$available_contexts" | sed -n '2p')"
                            if [ -z "$current_context" ] || [ -n "$extra_context" ]; then
                                echo "Kubeconfig must have a current-context or exactly one context; update the iximiuz-kubeconfig Jenkins credential." >&2
                                exit 1
                            fi
                            kubectl config use-context "$current_context"
                        fi

                        actual_server="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
                        if [ "$actual_server" != "$KUBERNETES_SERVER" ]; then
                            echo "Kubernetes context must target $KUBERNETES_SERVER (found: $actual_server)" >&2
                            exit 1
                        fi
                        kubectl cluster-info

                        kubectl create configmap "$SOURCE_CONFIGMAP" \
                            --from-file=index.js \
                            --from-file=package.json \
                            --from-file=package-lock.json \
                            --dry-run=client -o yaml | kubectl apply -f -
                        kubectl apply -f k8s/app.yaml
                        kubectl rollout restart "deployment/$APP_NAME"
                        kubectl rollout status "deployment/$APP_NAME" --timeout=180s
                        kubectl wait --for=condition=Ready pod -l app=myapp --timeout=180s
                        kubectl get pods -l app=myapp
                        ready_replicas="$(kubectl get deployment "$APP_NAME" -o jsonpath='{.status.readyReplicas}')"
                        if [ "${ready_replicas:-0}" -lt 1 ]; then
                            echo "Deployment has fewer than one ready replica" >&2
                            exit 1
                        fi

                        kubectl port-forward "service/$APP_NAME" 18444:80 >/tmp/myapp-port-forward.log 2>&1 &
                        port_forward_pid=$!
                        trap 'kill "$port_forward_pid" 2>/dev/null || true; rm -f "$kubeconfig_copy"' EXIT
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
}
