//! The process list: /proc once a second (names only, never command lines), or a fixed synthetic list.
use crate::list::Row;
use std::collections::HashMap;
use std::process::Command;
use std::time::Instant;

fn hash(a: u64, b: u64) -> u64 {
    let mut x = a.wrapping_mul(0x9e37_79b9_7f4a_7c15) ^ b.wrapping_mul(0xbf58_476d_1ce4_e5b9);
    x ^= x >> 31;
    x = x.wrapping_mul(0x94d0_49bb_1331_11eb);
    x ^ (x >> 29)
}

/// 400 rows; the names are fixed, the values move a little with `tick`.
pub fn fake(tick: u64) -> Vec<Row> {
    const SPECIAL: [&str; 14] = [
        "Hyprland",
        "Zo\u{eb}'s caf\u{e9}-daemon",
        "na\u{ef}ve-indexer (\u{e5}ng\u{f6})",
        "\u{5fae}\u{4fe1} WeChat",
        "\u{65e5}\u{672c}\u{8a9e}\u{5165}\u{529b}\u{30b5}\u{30fc}\u{30d3}\u{30b9}",
        "\u{d55c}\u{ae00} \u{c785}\u{b825}\u{ae30}",
        "\u{62e}\u{62f}\u{645}\u{629} \u{627}\u{644}\u{646}\u{638}\u{627}\u{645}",
        "\u{5e9}\u{5d9}\u{5e8}\u{5d5}\u{5ea} \u{5de}\u{5e2}\u{5e8}\u{5db}\u{5ea}",
        "rocket \u{1f680} launcher \u{1f389}",
        "a-very-long-process-name-that-cannot-possibly-fit-in-the-name-column-and-must-be-cut",
        "Illinois-1lI|O0 WAVE To.",
        "\u{f1}and\u{fa}-exporter",
        "quickshell",
        "pipewire",
    ];
    const BASE: [&str; 24] = [
        "chromium", "foot", "waybar", "systemd", "dbus-broker", "nvim", "rust-analyzer", "python3", "node", "containerd", "kworker/0:1", "gvfsd", "xdg-portal", "wireplumber",
        "swaybg", "mako", "ssh-agent", "bluetoothd", "NetworkManager", "cupsd", "polkitd", "upowerd", "tailscaled", "ollama",
    ];
    let mut rows: Vec<Row> = (0..400u64)
        .map(|i| {
            let special = SPECIAL.get(i as usize);
            let name = special.map_or_else(|| format!("{}-{}", BASE[(hash(i, 1) % BASE.len() as u64) as usize], i), |s| (*s).to_owned());
            let busy = hash(i, 2).is_multiple_of(5);
            let cpu = if busy { (hash(i, 100 + tick) % 800) as f32 / 10.0 / (1.0 + i as f32 / 20.0) } else { 0.0 };
            let mem = 3_800_000 / (1 + i / 2) + hash(i, 3) % 900 + hash(i, 200 + tick) % 300;
            let gpu = if i < 9 { 2048 / (i + 1) + hash(i, 300 + tick) % 4 } else { 0 };
            Row { pid: 900 + i as u32 * 37 + (hash(i, 4) % 30) as u32, name, cpu, mem: if BASE[(hash(i, 1) % BASE.len() as u64) as usize].starts_with("kworker") && special.is_none() { 0 } else { mem }, gpu }
        })
        .collect();
    // a few rows longer than most memory values
    rows[1].mem = 11_800_000;
    rows
}

/// Reads /proc. The order of the first sample (memory, largest first) is kept; new processes go last.
#[derive(Default)]
pub struct Proc {
    order: Vec<u32>,
    ticks: HashMap<u32, u64>,
    gpu: HashMap<u32, u64>,
    last: Option<Instant>,
    samples: u32,
}

impl Proc {
    fn gpu(&mut self) {
        // per process GPU memory is only offered by the driver's own tool
        let out = Command::new("timeout").args(["3", "nvidia-smi", "pmon", "-c", "1", "-s", "m"]).output();
        let Ok(out) = out else { return };
        self.gpu = String::from_utf8_lossy(&out.stdout)
            .lines()
            .filter(|l| !l.starts_with('#'))
            .filter_map(|l| {
                let f: Vec<&str> = l.split_whitespace().take(4).collect();
                Some((f.get(1)?.parse().ok()?, f.get(3)?.parse().ok()?))
            })
            .collect();
    }

    pub fn sample(&mut self) -> Vec<Row> {
        if self.samples.is_multiple_of(3) {
            self.gpu();
        }
        self.samples += 1;
        let elapsed = self.last.replace(Instant::now()).map_or(0.0, |t| t.elapsed().as_secs_f32());
        let mut now: HashMap<u32, Row> = HashMap::new();
        let mut ticks = HashMap::new();
        for entry in std::fs::read_dir("/proc").into_iter().flatten().flatten() {
            let Some(pid) = entry.file_name().to_str().and_then(|s| s.parse::<u32>().ok()) else { continue };
            // stat holds the short name in brackets and the counters after it
            let Ok(stat) = std::fs::read(entry.path().join("stat")) else { continue };
            let stat = String::from_utf8_lossy(&stat);
            let (Some(open), Some(close)) = (stat.find('('), stat.rfind(')')) else { continue };
            let f: Vec<&str> = stat[close + 1..].split_whitespace().collect();
            let n = |i: usize| f.get(i).and_then(|s| s.parse::<u64>().ok()).unwrap_or(0);
            let t = n(11) + n(12);
            // 100 ticks a second, 4 KiB pages
            let cpu = match self.ticks.get(&pid) {
                Some(&was) if elapsed > 0.0 => t.saturating_sub(was) as f32 / elapsed,
                _ => 0.0,
            };
            ticks.insert(pid, t);
            now.insert(pid, Row { pid, name: stat[open + 1..close].to_owned(), cpu, mem: n(21) * 4, gpu: self.gpu.get(&pid).copied().unwrap_or(0) });
        }
        self.ticks = ticks;
        self.order.retain(|p| now.contains_key(p));
        let known: std::collections::HashSet<u32> = self.order.iter().copied().collect();
        let mut new: Vec<&Row> = now.values().filter(|r| !known.contains(&r.pid)).collect();
        new.sort_by(|a, b| b.mem.cmp(&a.mem).then(a.pid.cmp(&b.pid)));
        self.order.extend(new.into_iter().map(|r| r.pid));
        self.order.iter().filter_map(|p| now.remove(p)).collect()
    }
}
