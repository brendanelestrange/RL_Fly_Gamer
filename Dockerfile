# syntax=docker/dockerfile:1
# Fly brain viewer (fly_viewer.py) in a container. See docker/README.md.
# Base images are pinned by digest so a rebuild never silently pulls a different OS or Julia.
# Dependabot (.github/dependabot.yml) proposes digest updates as pull requests.
FROM julia:1.13.4-bookworm@sha256:72f205436cbae705df7d816f9a40443e5d4b5d40d8ed768cfd6708d4edea0524 AS julia

FROM python:3.12-slim-bookworm@sha256:44cf1793efa7c7a476bb0f2cff81443f4a072c90c1cb127e2924933daa3e8c64
ARG UID=10001
RUN useradd --system --uid ${UID} --home-dir /home/fly --create-home --shell /usr/sbin/nologin fly

# Python packages: exact versions and hashes from docker/requirements.txt, prebuilt wheels only (nothing compiled here)
COPY docker/requirements.txt /tmp/requirements.txt
RUN python -m venv /opt/venv \
 && PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1 \
    /opt/venv/bin/pip install --require-hashes --only-binary=:all: -r /tmp/requirements.txt \
 && rm /tmp/requirements.txt

COPY --from=julia /usr/local/julia /usr/local/julia

ENV PATH=/opt/venv/bin:/usr/local/julia/bin:$PATH \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    SDL_VIDEODRIVER=dummy \
    JULIA_DEPOT_PATH=/opt/julia-depot \
    PYTHON_JULIAPKG_EXE=/usr/local/julia/bin/julia \
    PYTHON_JULIAPKG_PROJECT=/opt/julia-env \
    FLYBRAIN_CONNECTOME=/data/connections_princeton.csv \
    FLYBRAIN_COORDS=/data/coordinates_princeton.csv \
    FLYBRAIN_CACHE=/cache \
    FLY_VIEWER_BIND=0.0.0.0 \
    FLY_VIEWER_PORT=8303 \
    FLY_VIEWER_WATCHDOG=1

WORKDIR /app
COPY FlyBrain/ FlyBrain/
COPY players/ players/
COPY viewer/ viewer/
COPY fly_games.py fly_gym.py fly_viewer.py ./

# Download PythonCall and precompile FlyBrain now, so the running container needs no internet and starts faster.
# The depot stays writable by the app user only because Julia may refresh compile caches on its own.
RUN python -c "import fly_gym; fly_gym.start_julia(0)" \
 && mkdir -p /cache \
 && chown -R fly:fly /opt/julia-depot /opt/julia-env /cache \
 && python -m compileall -q /app
ENV PYTHON_JULIAPKG_OFFLINE=yes

USER fly
EXPOSE 8303
VOLUME ["/cache"]
HEALTHCHECK --interval=30s --timeout=5s --start-period=15m --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(urllib.request.urlopen('http://127.0.0.1:8303/healthz', timeout=4).status != 200)"
# fly_viewer.py exits cleanly on Ctrl+C (SIGINT), so `docker stop` sends that
STOPSIGNAL SIGINT
CMD ["python", "fly_viewer.py", "--no-open"]
