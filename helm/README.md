# kali-sshd Helm chart

Deploys [kali-sshd](https://github.com/Treboada/docker-kali-sshd) — Kali Linux
with the SSH daemon listening as the container process — into Kubernetes.

## Install

Leave `auth.password` empty and the chart generates a random 24 character
password on install, stores it in its own Secret and prints it in the release
notes. Upgrades keep the password that is already in that Secret.

```sh
helm install kali-sshd ./helm -n kali --create-namespace

# read the generated password later
helm get notes kali-sshd -n kali
# or straight from the secret
kubectl -n kali get secret kali-sshd-kali-sshd \
  -o jsonpath='{.data.KALI_PASS}' | base64 -d
```

To control the password instead, pass your own:

```sh
helm install kali-sshd ./helm -n kali --create-namespace \
  --set auth.password='yourSecretPasswordHere'
```

Prefer a secret you manage yourself when the password should never sit in a
Helm release:

```sh
kubectl create namespace kali
kubectl -n kali create secret generic kali-sshd-auth \
  --from-literal=KALI_PASS='yourSecretPasswordHere'

helm install kali-sshd ./helm -n kali --set auth.existingSecret=kali-sshd-auth
```

## Values

`image.repository`, `image.tag`, `image.pullPolicy`
: Image coordinates. An empty `image.tag` falls back to `Chart.appVersion`, which is `latest`.

`auth.password`, `auth.existingSecret`, `auth.secretKey`
: Root password. Empty `auth.password` means the chart generates one and prints it in the release notes; `auth.existingSecret` delegates to a secret you own; the key defaults to `KALI_PASS`.

`ssh.port`
: Port sshd listens on, `10022` by default. Drives `KALI_PORT`, the container port and the Service target port, so they cannot drift apart.

`service.type`, `service.port`, `service.nodePort`, `service.annotations`
: Service shape (`NodePort` by default). `service.port` defaults to `ssh.port`; an empty `nodePort` lets the cluster allocate one.

`replicaCount`, `resources`, `nodeSelector`, `tolerations`, `affinity`, `podAnnotations`, `podSecurityContext`, `securityContext`, `imagePullSecrets`
: Standard workload knobs, empty by default.

## Behaviour worth knowing

- With no `auth.password` the chart generates a 24 character alphanumeric password, stores it in the chart-owned Secret and prints it in `NOTES.txt`. Under `helm upgrade` the password already stored in the Secret is reused, so pods do not get silently rotated. Outside a cluster (`helm template`, `--dry-run`) `lookup` returns nothing, so each render generates a new password.
- Changing `auth.password` changes the rendered secret, and the `checksum/secret` pod annotation rolls the pods. That only applies when the chart owns the secret; with `auth.existingSecret` you restart the pods yourself.
- The container runs `sshd` as root with password authentication enabled, and the Service is `NodePort`: anything that reaches the node can attempt a login. Restrict exposure deliberately, and prefer `auth.existingSecret` over `auth.password`.
- `helm uninstall` removes the chart-owned secret. A secret you created and referenced through `auth.existingSecret` stays behind.

## Uninstall

```sh
helm uninstall kali-sshd -n kali
```
