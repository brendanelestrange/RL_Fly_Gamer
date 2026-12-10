# Running the viewer as an auto-updating Docker server

The container runs `fly_viewer.py` (the live page where the trained players, Flappy Bird included, play next to the
fly brain firing). Every push to `main` builds a new image on GitHub, and Watchtower on the server swaps the
running container for it within about 5 minutes.

```
push to main ──> GitHub Actions builds + smoke-tests the image ──> ghcr.io/brendanelestrange/rl_fly_gamer:main
                                                                          │  (Watchtower checks every 5 min)
your PC: docker compose ──> flybrain-viewer  <── Watchtower pulls it and restarts the viewer
                             http://localhost:8303
```

## One-time setup (Windows PC with Docker Desktop)

1. Install [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) (WSL 2 backend). In
   Settings > General, turn on "Start Docker Desktop when you sign in" so the server comes back after a reboot.
2. Put `connections_princeton.csv` (and, if you have it, `coordinates_princeton.csv`) in one folder, for example
   `E:\final_cs303`. The image never contains them.
3. In the repo folder: copy `docker\.env.example` to `.env` and set `FLY_DATA_DIR=E:/final_cs303`.
4. `docker compose up -d`, then open http://localhost:8303. The first start reads the whole connectome
   (a few minutes); later starts use the caches in the `cache` volume.

Useful commands: `docker compose ps` (health), `docker compose logs -f viewer`, `docker compose logs watchtower`,
`docker compose down` (stop; caches are kept).

### Repository owner, once

- **Actions enabled:** Settings > Actions > General must allow actions. The workflow asks for `packages: write`
  itself, so no secret has to be added.
- **Package visibility:** the first push creates the package `rl_fly_gamer` under the owner's GitHub Packages,
  private by default. Either make it public (Package settings > Change visibility), or give every server a classic
  token with only `read:packages` in `.env` as `GHCR_USER` / `GHCR_TOKEN`.
- **Protect `main`** (Settings > Branches): require a pull request with a review before merging. With auto-update,
  whoever can push to `main` is running code on the server about 5 minutes later.

## Options

| Want | Set in `.env` |
|---|---|
| Open it from other devices at home | `FLY_PUBLISH=8303` and `FLY_ALLOWED_HOSTS=<LAN IP or PC name>`; Windows will ask to allow it through the firewall (allow **Private** networks only) |
| Hold a version (no auto-update) | `FLY_IMAGE=ghcr.io/brendanelestrange/rl_fly_gamer:sha-1234abc` (tags are listed on the package page) |
| Roll back a bad update | same as above with the last good `sha-` tag, then `docker compose up -d`; or revert the commit on `main` |
| Check for updates more or less often | `FLY_UPDATE_INTERVAL=<seconds>` |
| Build locally instead of pulling | `docker build -t flybrain-viewer:local .` and `FLY_IMAGE=flybrain-viewer:local` |

**Internet access:** don't forward a router port to it. The page has no login and every viewer shares the controls
(pause, switch player). Use [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/)
with a Cloudflare Access policy (email login) in front, and add the tunnel's host name to `FLY_ALLOWED_HOSTS`.

## Security and stability review

What was checked across the repo and the new server setup, and what was done about it.

### Fixed in this change

| Finding | Fix |
|---|---|
| `fly_gym.py` on `main` didn't parse (the comments PR left `def __init__` of `FlyBrainPlayer` over-indented), so no command ran | indentation fixed |
| The viewer only listened on 127.0.0.1, so it couldn't be reached from outside a container | `--bind` / `FLY_VIEWER_BIND` (still 127.0.0.1 by default); the image listens on 0.0.0.0 inside the container while compose publishes it only on the host's 127.0.0.1 |
| `POST /control` read whatever `Content-Length` said into memory | bodies over 4 KB are refused (413) |
| Every open tab holds a server thread forever, with no limit | at most 16 viewers at once (503 after that) |
| Connectome caches (`.jls`) were written next to the csv | `FLYBRAIN_CACHE` puts them in a volume only the container writes; the csv is mounted read-only |
| A hung game loop would look alive | `/healthz` (answered only from inside the container) fails after 10 min without progress, and the watchdog exits so the restart policy starts a fresh process |

### Already good, kept

- The page refuses requests whose `Host` isn't localhost (or a name you add) and cross-site `Origin`s, which blocks
  DNS rebinding and other sites driving the controls. Extra names come only from `FLY_ALLOWED_HOSTS`.
- Players load with `np.load(..., allow_pickle=False)`, so a `.npz` can't run code.
- No secrets anywhere in the git history (scanned for tokens, keys and passwords).

### How the setup is hardened

- **No secrets in the image or repo.** The workflow uses the built-in `GITHUB_TOKEN`. The only optional secret is a
  `read:packages` token in the git-ignored `.env`. `.dockerignore` keeps `.git`, `.env*`, csv files and caches out
  of the build.
- **Non-root, minimal privileges.** The viewer runs as uid 10001 with every Linux capability dropped,
  `no-new-privileges`, a 6 GB memory cap and a process limit. The app code is root-owned, so the app can't rewrite itself.
- **Pinned supply chain.** Python and Julia base images are pinned by digest. Python packages are pinned by
  version and hash, from prebuilt wheels only. GitHub Actions are pinned to commit SHAs. Watchtower is pinned by
  digest. Dependabot opens weekly PRs to update them, which go through the normal review.
- **No inbound ports for updates.** Watchtower pulls, so there's no webhook endpoint (and no webhook secret) to protect.
- **Offline at run time.** Julia packages are downloaded and precompiled while the image is built, and
  `PYTHON_JULIAPKG_OFFLINE=yes` stops the container from fetching anything when it starts.
- **CI checks before publishing.** Each build starts Julia offline inside the image and checks that it doesn't run
  as root. Pull requests only build and test; nothing is pushed from them, and fork PRs get a read-only token.
- **Stability.** `restart: unless-stopped`, healthcheck plus watchdog, log rotation (3 × 10 MB per container), caches in a
  volume so updates restart in seconds, `init: true` and SIGINT as the stop signal so `docker stop` is instant
  and clean.

### Known risks, accepted or for later

- **Watchtower has the Docker socket**, which is root-equivalent on the Docker host (inside Docker Desktop's VM on
  Windows). Mitigated by pinning it by digest, `--label-enable` (it only touches the viewer), and leaving its HTTP
  API off. The alternative is a scheduled `docker compose pull && docker compose up -d` from Windows Task Scheduler.
- **Auto-deploy trusts `main`.** Branch protection (above) is the control. Container isolation limits what
  bad code could reach: the read-only data folder and the cache volume, nothing else on the PC.
- **No login on the viewer.** Fine on localhost or a home network. Internet access needs the Cloudflare Access
  setup above.
- **Root filesystem is writable**, because juliacall takes a lock file in its Julia environment at start-up. The app
  code is still not writable by the app user.
- **Julia `deserialize` of cache files** can run code from a crafted file. Only the container writes the cache
  volume, so don't copy `.jls` files into it from elsewhere.
- **Paths are put into Julia code strings** (`raw"..."`). They come only from your own settings, so this isn't
  reachable from the page.
- Images are `linux/amd64` only (Box2D publishes no Linux ARM wheels for Python 3.12), so a Raspberry Pi or ARM VPS
  would need a source build.
