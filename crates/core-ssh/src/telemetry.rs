use crate::{SshError, SshResult};

// Print only bounded numeric counters, with one line per source. /proc/stat guest
// times are already counted in user/nice and must not be included twice.
pub(crate) const READ_COUNTERS: &str = r#"LC_ALL=C awk '
FILENAME=="/proc/stat" && $1=="cpu" {for(i=2;i<=9;i++) total+=$i; idle=$5+$6}
FILENAME=="/proc/meminfo" && $1=="MemTotal:" {mem=$2}
FILENAME=="/proc/meminfo" && $1=="MemAvailable:" {avail=$2; have_avail=1}
FILENAME=="/proc/uptime" {up=$1}
FILENAME=="/proc/net/dev" && $1 ~ /:$/ && $1!="lo:" {rx+=$2; tx+=$10}
END {if (!mem || !have_avail || !total || !up) exit 1; printf "%.0f %.0f %.0f %.0f %.2f %.0f %.0f\n",total,idle,mem,avail,up,rx,tx}
' /proc/stat /proc/meminfo /proc/uptime /proc/net/dev"#;

#[derive(Clone, Debug)]
pub struct HostCounters {
    ticks: u64,
    idle: u64,
    pub memory_bytes: u64,
    pub used_bytes: u64,
    pub uptime: f64,
    received: u64,
    sent: u64,
}

impl HostCounters {
    pub(crate) fn parse(data: &[u8]) -> SshResult<Self> {
        let invalid = || SshError::Channel("Host telemetry unavailable".into());
        let mut words = std::str::from_utf8(data)
            .map_err(|_| invalid())?
            .split_whitespace();
        let mut integer = || {
            words
                .next()
                .and_then(|w| w.parse::<u64>().ok())
                .ok_or_else(invalid)
        };
        let ticks = integer()?;
        let idle = integer()?;
        let total = integer()?;
        let available = integer()?;
        let uptime: f64 = words
            .next()
            .and_then(|s| s.parse().ok())
            .ok_or_else(invalid)?;
        let received = words
            .next()
            .and_then(|s| s.parse().ok())
            .ok_or_else(invalid)?;
        let sent = words
            .next()
            .and_then(|s| s.parse().ok())
            .ok_or_else(invalid)?;
        if words.next().is_some()
            || idle > ticks
            || available > total
            || total == 0
            || !uptime.is_finite()
            || uptime <= 0.0
        {
            return Err(invalid());
        }
        Ok(Self {
            ticks,
            idle,
            memory_bytes: total.checked_mul(1024).ok_or_else(invalid)?,
            used_bytes: (total - available) * 1024,
            uptime,
            received,
            sent,
        })
    }
    /// CPU utilization and aggregate receive/transmit bytes per second between samples.
    pub fn rates(&self, previous: &Self) -> Option<(f64, f64, f64)> {
        let ticks = self.ticks.checked_sub(previous.ticks)?;
        let idle = self.idle.checked_sub(previous.idle)?;
        let seconds = self.uptime - previous.uptime;
        if ticks == 0 || idle > ticks || seconds <= 0.0 {
            return None;
        }
        Some((
            100.0 * (ticks - idle) as f64 / ticks as f64,
            self.received.checked_sub(previous.received)? as f64 / seconds,
            self.sent.checked_sub(previous.sent)? as f64 / seconds,
        ))
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rates_use_counter_deltas_and_reject_resets() {
        let a = HostCounters::parse(b"1000 700 4000 1000 100.0 500 200").unwrap();
        let b = HostCounters::parse(b"1100 725 4000 800 102.0 1500 600").unwrap();
        assert_eq!(b.rates(&a), Some((75.0, 500.0, 200.0)));
        assert_eq!(a.rates(&b), None);
        assert!(HostCounters::parse(b"1 9 2 1 NaN 0 0").is_err());
    }
}
