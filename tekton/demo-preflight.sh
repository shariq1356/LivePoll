#!/usr/bin/env bash
# Check the demo after Sandbox inactivity and before pushing to main.
set -euo pipefail

namespace=sharoq1356-dev
context=${OPENSHIFT_CONTEXT:-sharoq1356-dev/api-rm3-7wse-p1-openshiftapps-com:6443/sharoq1356}
sandbox() { oc --context "$context" -n "$namespace" "$@"; }
argo() { minikube -p minikube kubectl -- --context=minikube -n argocd "$@"; }

if [[ $(sandbox get deploy el-livepoll-github -o jsonpath='{.status.readyReplicas}') != 1 ]]; then
  printf '%s\n' 'Webhook listener is idle. Restore it before pushing:' >&2
  printf 'oc --context %s -n %s scale deploy/el-livepoll-github --replicas=1\n' \
    "$context" "$namespace" >&2
  exit 1
fi

host=$(sandbox get route livepoll-github-webhook -o jsonpath='{.spec.host}')
# A GET does not enqueue a build. The ready listener rejects it with 400 or 405.
status=$(curl -sS --max-time 8 -o /dev/null -w '%{http_code}' "https://$host/")
case "$status" in
  400|405) printf 'Webhook listener reachable (HTTP %s for GET)\n' "$status" ;;
  *) printf 'Webhook listener returned HTTP %s\n' "$status" >&2; exit 1 ;;
esac

sandbox wait --for=condition=Ready pod/vault-0 --timeout=10s
sandbox exec vault-0 -- vault status >/dev/null
sandbox wait --for=condition=Ready secretstore/livepoll-vault --timeout=10s
sandbox wait --for=condition=Ready externalsecret/livepoll-mongodb-uri --timeout=10s

# A healthy Argo UI alone does not prove the controller can render Git.
minikube -p minikube kubectl -- --context=minikube wait \
  --for=condition=Ready node/minikube --timeout=15s
argo rollout status deployment/argocd-repo-server --timeout=15s
argo rollout status statefulset/argocd-application-controller --timeout=15s

app=$(argo get application livepoll-dev \
  -o jsonpath='{.spec.source.targetRevision}{" "}{.spec.syncPolicy.automated.enabled}{" "}{.status.sync.status}{" "}{.status.health.status}')
if [[ $app != 'gitops/dev true Synced Healthy' ]]; then
  printf 'Check Argo CD for livepoll-dev. Current status: %s\n' "$app" >&2
  exit 1
fi

host=$(sandbox get route livepoll -o jsonpath='{.spec.host}')
curl -fsS --max-time 10 -o /dev/null -w 'LivePoll HTTP %{http_code}\n' "https://$host/"
