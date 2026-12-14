#!/usr/bin/env bash
# SPDX-License-Identifier: LGPL-2.1-or-later
set -eux
set -o pipefail

# Test DefaultUMask= in system.conf

# shellcheck source=test/units/util.sh
. "$(dirname "$0")"/util.sh

at_exit() {
    set +e

    rm -f /run/systemd/system.conf.d/50-default-umask.conf
    rm -f /run/systemd/system/TEST-07-PID1-umask-strict.service
    rm -f /run/systemd/system/TEST-07-PID1-umask-loose.service
    rm -f /run/systemd/system/TEST-07-PID1-umask-plain.service
    rm -rf /run/systemd/system/TEST-07-PID1-umask-plain.service.d
    systemctl daemon-reload
}

trap at_exit EXIT

mkdir -p /run/systemd/system.conf.d /run/systemd/system

# Unset: the built-in default stays 0022.
assert_eq "$(systemctl show -P DefaultUMask)" "0022"
assert_eq "$(systemd-run --wait --pipe -q bash -c umask)" "0022"

cat >/run/systemd/system/TEST-07-PID1-umask-strict.service <<UNIT
[Service]
Type=oneshot
UMask=0077
ExecStart=true
UNIT

cat >/run/systemd/system/TEST-07-PID1-umask-loose.service <<UNIT
[Service]
Type=oneshot
UMask=0002
ExecStart=true
UNIT

cat >/run/systemd/system/TEST-07-PID1-umask-plain.service <<UNIT
[Service]
Type=oneshot
ExecStart=true
UNIT

cat >/run/systemd/system.conf.d/50-default-umask.conf <<CONF
[Manager]
DefaultUMask=0027
CONF
systemctl daemon-reload

assert_eq "$(systemctl show -P DefaultUMask)" "0027"

# Units that do not set UMask= get the configured default, transient units included.
assert_eq "$(systemctl show -P UMask TEST-07-PID1-umask-plain.service)" "0027"
assert_eq "$(systemd-run --wait --pipe -q bash -c umask)" "0027"

# Units that set UMask= keep their own value, whether stricter or looser.
assert_eq "$(systemctl show -P UMask TEST-07-PID1-umask-strict.service)" "0077"
assert_eq "$(systemctl show -P UMask TEST-07-PID1-umask-loose.service)" "0002"
assert_eq "$(systemd-run --wait --pipe -q -p UMask=0077 bash -c umask)" "0077"

# Drop-ins still override the default.
mkdir -p /run/systemd/system/TEST-07-PID1-umask-plain.service.d
cat >/run/systemd/system/TEST-07-PID1-umask-plain.service.d/50-umask.conf <<UNIT
[Service]
UMask=0007
UNIT
systemctl daemon-reload
assert_eq "$(systemctl show -P UMask TEST-07-PID1-umask-plain.service)" "0007"

# The empty string resets to the built-in default.
cat >/run/systemd/system.conf.d/50-default-umask.conf <<CONF
[Manager]
DefaultUMask=
CONF
systemctl daemon-reload
assert_eq "$(systemctl show -P DefaultUMask)" "0022"
assert_eq "$(systemd-run --wait --pipe -q bash -c umask)" "0022"

# Out-of-range values are rejected with a warning, and the default is kept.
cat >/run/systemd/system.conf.d/50-default-umask.conf <<CONF
[Manager]
DefaultUMask=01777
CONF
systemctl daemon-reload
assert_eq "$(systemctl show -P DefaultUMask)" "0022"
