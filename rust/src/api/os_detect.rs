//! OS detection from one exec probe.

/// Operating system of a remote host, from its probe output.
pub struct OsInfo {
    /// Simple Icons slug (ubuntu, debian, ..., windows, linux for generic).
    pub os_id: String,
    pub pretty_name: String,
    /// `uname -m` value, or `x86_64`-style best effort for Windows.
    pub arch: String,
}

/// The probe sent over exec. Stderr of every part is silenced.
pub const OS_PROBE: &str = "{ uname -s; uname -m; cat /etc/os-release; sw_vers; cat /etc/openwrt_release; pveversion; [ -f /etc/synoinfo.conf ] && echo SYNOLOGY; } 2>/dev/null";
/// Probe command for hosts that do not answer the POSIX probe.
pub const OS_PROBE_WINDOWS: &str = "cmd /c ver";

fn unquote(v: &str) -> String {
    v.trim().trim_matches(|c| c == '"' || c == '\'').to_string()
}

fn kv(lines: &[&str], key: &str) -> Option<String> {
    let prefix = format!("{key}=");
    lines.iter().find_map(|l| l.strip_prefix(prefix.as_str()).map(unquote))
}

fn map_linux_id(id: &str) -> Option<&'static str> {
    Some(match id {
        "ubuntu" => "ubuntu",
        "debian" => "debian",
        "fedora" => "fedora",
        "centos" => "centos",
        "rhel" | "redhat" => "redhat",
        "rocky" => "rockylinux",
        "almalinux" => "almalinux",
        "arch" | "archarm" | "endeavouros" | "artix" => "archlinux",
        "alpine" => "alpinelinux",
        "opensuse" | "opensuse-leap" | "opensuse-tumbleweed" | "opensuse-microos" | "sles" | "sled" | "suse" => {
            "opensuse"
        }
        "nixos" => "nixos",
        "gentoo" => "gentoo",
        "kali" => "kalilinux",
        "linuxmint" => "linuxmint",
        "manjaro" | "manjaro-arm" => "manjaro",
        "raspbian" => "raspberrypi",
        "pve" | "proxmox" => "proxmox",
        "openwrt" => "openwrt",
        "android" => "android",
        _ => return None,
    })
}

/// Parses the combined probe output.
pub fn parse_os_probe(output: &str) -> OsInfo {
    let lines: Vec<&str> = output.lines().map(|l| l.trim_end_matches('\r')).collect();
    let first = lines.first().map(|s| s.trim()).unwrap_or("");
    let arch =
        lines.get(1).map(|s| s.trim().to_string()).filter(|s| !s.contains(' ') && !s.is_empty()).unwrap_or_default();

    // Windows through MSYS/Cygwin ssh servers, or the cmd fallback output.
    let lower_first = first.to_lowercase();
    if lower_first.starts_with("mingw") || lower_first.starts_with("msys") || lower_first.starts_with("cygwin") {
        return OsInfo { os_id: "windows".into(), pretty_name: "Windows".into(), arch };
    }
    if let Some(l) = lines.iter().find(|l| l.contains("Microsoft Windows")) {
        return OsInfo { os_id: "windows".into(), pretty_name: l.trim().to_string(), arch: String::new() };
    }

    let pretty_os_release = kv(&lines, "PRETTY_NAME");
    let name_os_release = kv(&lines, "NAME");
    let id = kv(&lines, "ID").map(|s| s.to_lowercase());
    let id_like = kv(&lines, "ID_LIKE").map(|s| s.to_lowercase());

    // Order matters: appliances first (they are also Linux/Debian).
    if lines.iter().any(|l| l.trim() == "SYNOLOGY") {
        return OsInfo { os_id: "synology".into(), pretty_name: "Synology DSM".into(), arch };
    }
    if let Some(l) = lines.iter().find(|l| l.starts_with("pve-manager/")) {
        let ver = l.split('/').nth(1).unwrap_or("").to_string();
        return OsInfo { os_id: "proxmox".into(), pretty_name: format!("Proxmox VE {ver}").trim().to_string(), arch };
    }
    if let Some(d) = kv(&lines, "DISTRIB_ID").filter(|d| d.to_lowercase().contains("openwrt")) {
        let desc = kv(&lines, "DISTRIB_DESCRIPTION").unwrap_or(d);
        return OsInfo { os_id: "openwrt".into(), pretty_name: desc, arch };
    }
    if let Some(name) = lines.iter().find_map(|l| l.strip_prefix("ProductName:")) {
        let ver = lines.iter().find_map(|l| l.strip_prefix("ProductVersion:")).map(|s| s.trim()).unwrap_or("");
        return OsInfo {
            os_id: "apple".into(),
            pretty_name: format!("{} {}", name.trim(), ver).trim().to_string(),
            arch,
        };
    }
    if first == "Darwin" {
        return OsInfo { os_id: "apple".into(), pretty_name: "macOS".into(), arch };
    }
    match first {
        "FreeBSD" => return OsInfo { os_id: "freebsd".into(), pretty_name: "FreeBSD".into(), arch },
        "OpenBSD" => return OsInfo { os_id: "openbsd".into(), pretty_name: "OpenBSD".into(), arch },
        "NetBSD" => return OsInfo { os_id: "linux".into(), pretty_name: "NetBSD".into(), arch },
        "Android" => return OsInfo { os_id: "android".into(), pretty_name: "Android".into(), arch },
        _ => {}
    }

    let pretty = pretty_os_release.clone().or(name_os_release.clone());
    let mut os_id = id.as_deref().and_then(map_linux_id);
    if os_id.is_none() {
        if let Some(like) = &id_like {
            os_id = like.split_whitespace().find_map(map_linux_id);
        }
    }
    if os_id.is_none() && pretty.as_deref().map(|p| p.contains("Raspberry Pi")).unwrap_or(false) {
        os_id = Some("raspberrypi");
    }
    let os_id = os_id.unwrap_or("linux");
    let pretty_name = pretty.unwrap_or_else(|| if first.is_empty() { "Unknown".into() } else { first.to_string() });
    OsInfo { os_id: os_id.into(), pretty_name, arch }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn p(s: &str) -> OsInfo {
        parse_os_probe(s)
    }

    #[test]
    fn ubuntu() {
        let o = p("Linux\nx86_64\nPRETTY_NAME=\"Ubuntu 24.04.1 LTS\"\nNAME=\"Ubuntu\"\nVERSION_ID=\"24.04\"\nID=ubuntu\nID_LIKE=debian\n");
        assert_eq!(
            (o.os_id.as_str(), o.pretty_name.as_str(), o.arch.as_str()),
            ("ubuntu", "Ubuntu 24.04.1 LTS", "x86_64")
        );
    }
    #[test]
    fn debian_alpine_arch_rocky() {
        assert_eq!(p("Linux\naarch64\nPRETTY_NAME=\"Debian GNU/Linux 12 (bookworm)\"\nID=debian\n").os_id, "debian");
        assert_eq!(p("Linux\nx86_64\nPRETTY_NAME=\"Alpine Linux v3.20\"\nID=alpine\n").os_id, "alpinelinux");
        assert_eq!(p("Linux\nx86_64\nNAME=\"Arch Linux\"\nID=arch\n").os_id, "archlinux");
        assert_eq!(
            p("Linux\nx86_64\nNAME=\"Rocky Linux\"\nID=\"rocky\"\nID_LIKE=\"rhel centos fedora\"\n").os_id,
            "rockylinux"
        );
    }
    #[test]
    fn id_like_fallback() {
        assert_eq!(p("Linux\nx86_64\nNAME=\"Pop!_OS\"\nID=pop\nID_LIKE=\"ubuntu debian\"\n").os_id, "ubuntu");
        assert_eq!(p("Linux\nx86_64\nNAME=\"Weird\"\nID=weird\n").os_id, "linux");
    }
    #[test]
    fn raspberry() {
        let o = p("Linux\naarch64\nPRETTY_NAME=\"Raspbian GNU/Linux 12 (bookworm)\"\nID=raspbian\nID_LIKE=debian\n");
        assert_eq!(o.os_id, "raspberrypi");
    }
    #[test]
    fn macos() {
        let o = p("Darwin\narm64\nProductName:\t\tmacOS\nProductVersion:\t\t15.1\nBuildVersion:\t\t24B83\n");
        assert_eq!((o.os_id.as_str(), o.pretty_name.as_str(), o.arch.as_str()), ("apple", "macOS 15.1", "arm64"));
    }
    #[test]
    fn openwrt() {
        let o = p("Linux\nmips\nDISTRIB_ID='OpenWrt'\nDISTRIB_RELEASE='23.05.3'\nDISTRIB_DESCRIPTION='OpenWrt 23.05.3 r23809'\n");
        assert_eq!((o.os_id.as_str(), o.pretty_name.as_str()), ("openwrt", "OpenWrt 23.05.3 r23809"));
    }
    #[test]
    fn proxmox_beats_debian() {
        let o = p("Linux\nx86_64\nPRETTY_NAME=\"Debian GNU/Linux 12 (bookworm)\"\nID=debian\npve-manager/8.2.4/faa83925c9641325 (running kernel: 6.8.8-2-pve)\n");
        assert_eq!((o.os_id.as_str(), o.pretty_name.as_str()), ("proxmox", "Proxmox VE 8.2.4"));
    }
    #[test]
    fn synology() {
        assert_eq!(p("Linux\nx86_64\nSYNOLOGY\n").os_id, "synology");
    }
    #[test]
    fn bsd() {
        assert_eq!(p("FreeBSD\namd64\n").os_id, "freebsd");
        assert_eq!(p("OpenBSD\namd64\n").os_id, "openbsd");
    }
    #[test]
    fn windows() {
        assert_eq!(p("\nMicrosoft Windows [Version 10.0.19045.4291]\n").os_id, "windows");
        assert_eq!(p("MINGW64_NT-10.0-19045\nx86_64\n").os_id, "windows");
    }
    #[test]
    fn empty_is_generic() {
        let o = p("");
        assert_eq!(o.os_id, "linux");
    }
}
