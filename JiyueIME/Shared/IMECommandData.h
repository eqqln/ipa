#ifndef IMECommandData_h
#define IMECommandData_h

/* 主流程序员 / 管理员 / 运维命令词库：英文模式按前缀联想，回车直接补全上屏 */
typedef struct {
    const char *word;
    int freq;
} IMECommandItem;

static const IMECommandItem kIMECommands[] = {
    {"admin", 100000}, {"root", 99000}, {"configure", 97000}, {"sudo", 96000},
    {"chmod", 94000}, {"chown", 93000}, {"passwd", 92000}, {"ssh", 91000},
    {"git", 90000}, {"docker", 89000}, {"systemctl", 88000}, {"grep", 87000},
    {"find", 86000}, {"kill", 85000}, {"crontab", 84000}, {"nginx", 83000},
    {"mysql", 82000}, {"python", 81000}, {"python3", 80000}, {"pip", 79000},
    {"npm", 78000}, {"node", 77000}, {"vim", 76000}, {"bash", 75000},
    {"su", 74000}, {"whoami", 73000}, {"visudo", 72000}, {"useradd", 71000},
    {"usermod", 70000}, {"userdel", 69000}, {"groupadd", 68000}, {"groups", 67000},
    {"id", 66000}, {"chgrp", 65000}, {"umask", 64000}, {"setfacl", 63000},
    {"getfacl", 62000}, {"passwd", 61000}, {"chpasswd", 60000}, {"chage", 59000},
    {"sshd", 58000}, {"scp", 57000}, {"sftp", 56000}, {"rsync", 55000},
    {"curl", 54000}, {"wget", 53000}, {"ping", 52000}, {"traceroute", 51000},
    {"mtr", 50000}, {"netstat", 49000}, {"ss", 48000}, {"ifconfig", 47000},
    {"ip", 46000}, {"route", 45000}, {"nslookup", 44000}, {"dig", 43000},
    {"host", 42000}, {"tcpdump", 41000}, {"iptables", 40000}, {"ufw", 39000},
    {"firewall-cmd", 38000}, {"service", 37000}, {"journalctl", 36000}, {"dmesg", 35000},
    {"ps", 34000}, {"top", 33000}, {"htop", 32000}, {"free", 31000},
    {"df", 30000}, {"du", 29000}, {"killall", 28000}, {"pkill", 27000},
    {"nohup", 26000}, {"at", 25000}, {"tar", 24000}, {"gzip", 23000},
    {"gunzip", 22000}, {"zip", 21000}, {"unzip", 20000}, {"locate", 19000},
    {"egrep", 18000}, {"fgrep", 17000}, {"awk", 16000}, {"sed", 15000},
    {"cut", 14000}, {"sort", 13000}, {"uniq", 12000}, {"wc", 11000},
    {"head", 10000}, {"tail", 9900}, {"less", 9800}, {"more", 9700},
    {"cat", 9600}, {"echo", 9500}, {"printf", 9400}, {"tee", 9300},
    {"xargs", 9200}, {"ln", 9100}, {"cp", 9000}, {"mv", 8900},
    {"rm", 8800}, {"mkdir", 8700}, {"rmdir", 8600}, {"touch", 8500},
    {"stat", 8400}, {"file", 8300}, {"which", 8200}, {"whereis", 8100},
    {"type", 8000}, {"alias", 7900}, {"unalias", 7800}, {"export", 7700},
    {"env", 7600}, {"source", 7500}, {"sh", 7400}, {"zsh", 7300},
    {"pip3", 7200}, {"npx", 7100}, {"yarn", 7000}, {"pnpm", 6900},
    {"docker-compose", 6800}, {"kubectl", 6700}, {"helm", 6600}, {"make", 6500},
    {"cmake", 6400}, {"gcc", 6300}, {"g++", 6200}, {"clang", 6100},
    {"gdb", 6000}, {"valgrind", 5900}, {"vi", 5800}, {"nano", 5700},
    {"code", 5600}, {"apache2", 5500}, {"httpd", 5400}, {"mysqldump", 5300},
    {"psql", 5200}, {"redis-cli", 5100}, {"mongo", 5000}, {"sqlite3", 4900},
    {"php", 4800}, {"java", 4700}, {"javac", 4600}, {"mvn", 4500},
    {"gradle", 4400}, {"go", 4300}, {"cargo", 4200}, {"rustc", 4100},
    {"perl", 4000}, {"ruby", 3900}, {"bundle", 3800}, {"reboot", 3700},
    {"shutdown", 3600}, {"logout", 3500}, {"exit", 3400}, {"clear", 3300},
    {"history", 3200}, {"date", 3100}, {"cal", 3000}, {"uptime", 2900},
    {"uname", 2800}, {"hostname", 2700}, {"lscpu", 2600}, {"lsblk", 2500},
    {"fdisk", 2400}, {"mkfs", 2300}, {"mount", 2200}, {"umount", 2100},
    {"blkid", 2000}, {"ls", 1900}, {"pwd", 1800}, {"cd", 1700},
    {"tree", 1600}, {"basename", 1500}, {"dirname", 1400}, {"diff", 1300},
    {"patch", 1200}, {"cmp", 1100}, {"md5sum", 1000}, {"sha256sum", 990},
    {"openssl", 980}, {"base64", 970}, {"screen", 960}, {"tmux", 950},
    {"expect", 940}, {"script", 930}, {"ftp", 920}, {"telnet", 910},
    {"nc", 900}, {"socat", 890}, {"lsof", 880}, {"fuser", 870},
    {"strace", 860}, {"ltrace", 850}, {"perf", 840}, {"sar", 830},
    {"vmstat", 820}, {"iostat", 810}, {"iotop", 800}, {"sysctl", 790},
    {"ulimit", 780}, {"getent", 770}, {"logger", 760}, {"write", 750},
    {"wall", 740}, {"mail", 730}, {"sendmail", 720}, {"install", 710},
    {"config", 700}, {"configuration", 690}, {"setup", 680}, {"init", 670},
    {"restart", 660}, {"start", 650}, {"stop", 640}, {"status", 630},
    {"enable", 620}, {"disable", 610}, {"reload", 600}, {"daemon", 590},
    {"environment", 580}, {"variable", 570}, {"permission", 560}, {"execute", 550},
    {"recursive", 540}, {"force", 530}, {"verbose", 520}, {"quiet", 510},
    {"standard", 500}, {"output", 490}, {"input", 480}, {"error", 470},
    {"package", 460}, {"update", 450}, {"upgrade", 440}, {"remove", 430},
    {"search", 420}, {"list", 410}, {"info", 400}, {"help", 390},
    {"version", 380}, {"commit", 370}, {"push", 360}, {"pull", 350},
    {"clone", 340}, {"branch", 330}, {"checkout", 320}, {"merge", 310},
    {"rebase", 300}, {"stash", 290}, {"reset", 280}, {"revert", 270},
    {"build", 260}, {"deploy", 250}, {"test", 240}, {"run", 230},
    {"login", 220}, {"auth", 210}, {"token", 200}
};
static const int kIMECommandCount = (int)(sizeof(kIMECommands) / sizeof(kIMECommands[0]));

#endif
