# Dockerfile — run the monitor in a container (stretch goal).
#
# What it is:
#   A way to test the scripts without installing anything on your
#   server: build the image, run it, and the scripts run inside the
#   container on a schedule (or once, with `docker run`).
#
# Limits you should know (good interview material):
#   - A container sees the CONTAINER's CPU, memory and disk, not the
#     host's. system_monitor and disk_report numbers are container numbers.
#   - ping needs extra permission in a container: run with
#     --cap-add=NET_RAW or network checks will report "Operation not
#     permitted" (see network_monitor.sh).
#   - systemctl does not run inside a plain container, so the watchdog
#     can only check with pgrep-style logic in that case. On a real
#     server (the normal setup) it uses systemctl as written.
#   - cron inside a container needs the cron daemon running in the
#     foreground — that is what the CMD below does.
#
# Build and run:
#   docker build -t linux-network-monitor .
#   docker run --rm --cap-add=NET_RAW linux-network-monitor
#   # Or keep it running on a schedule:
#   docker run -d --name monitor --cap-add=NET_RAW linux-network-monitor

FROM ubuntu:24.04

# Avoid interactive prompts during apt install.
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        bash \
        procps \
        iproute2 \
        iputils-ping \
        dnsutils \
        netcat-openbsd \
        curl \
        cron \
        ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/linux-network-monitor
COPY . /opt/linux-network-monitor

RUN chmod +x scripts/*.sh \
    && mkdir -p logs reports

# Run the daily report once, then start cron in the foreground.
# (The install_cron.sh schedule is for a real server; inside the
# container, cron is started here so the same schedule can run.)
CMD ["bash", "-c", "./scripts/daily_report.sh || true; exec cron -f"]
