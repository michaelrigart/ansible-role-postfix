ARG IMAGE
FROM ${IMAGE}
RUN echo 'APT::Install-Recommends "false";' > /etc/apt/apt.conf.d/99-no-recommends \
  && apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y systemd systemd-sysv python3 python3-apt sudo \
  && rm -f /usr/sbin/policy-rc.d
CMD ["/sbin/init"]
