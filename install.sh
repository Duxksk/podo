#!/bin/bash

echo "[1/6] 필수 패키지 설치 중..."
sudo apt update
sudo apt install -y mpv ffmpeg python3-pip udev alsa-utils udiskie
pip3 install --user mutagen watchdog

# ------------------------------
# 2️⃣ Python 자동 플레이어 코드 생성
echo "[2/6] Python RETRO Music Player 자동 재생 코드 생성..."
PLAYER_FILE="$HOME/retro_player_auto.py"
cat > "$PLAYER_FILE" << 'EOF'
#!/usr/bin/env python3
import os, subprocess, time, random
from mutagen.id3 import ID3
from watchdog.observers import Observer
from watchdog.events import FileSystemEventHandler

MEDIA_PATHS = ["/media", "/mnt", "/cdrom"]
EXT = (".mp3", ".flac", ".wav", ".ogg")
PLAYLIST_FILE = os.path.expanduser("~/.retro_playlist_auto.txt")
RANDOM_PLAY = True
cassette_device = "hw:1,0"

def scan_media():
    songs = []
    for root in MEDIA_PATHS:
        for path, _, files in os.walk(root):
            for f in files:
                if f.lower().endswith(EXT):
                    songs.append(os.path.join(path,f))
    songs.sort()
    if RANDOM_PLAY:
        random.shuffle(songs)
    return songs

def play_song(path):
    subprocess.Popen(["pkill","mpv"])
    subprocess.Popen(["mpv","--no-terminal",path])

# ------------------------------
# USB/CD/DVD 자동 감지 이벤트 핸들러
class MediaHandler(FileSystemEventHandler):
    def on_created(self, event):
        if event.is_directory:
            update_playlist_and_play()

def update_playlist_and_play():
    global songs, index
    songs = scan_media()
    if songs:
        index = 0
        play_song(songs[index])
        print_status()

def print_status():
    try:
        tags = ID3(songs[index])
        title = str(tags.get("TIT2", ["Unknown"])[0])
        artist = str(tags.get("TPE1", ["Unknown"])[0])
        album = str(tags.get("TALB", ["Unknown"])[0])
    except:
        title, artist, album = "Unknown","Unknown","Unknown"
    print(f"\n▶ 재생 중: {title} - {artist} [{album}] ({index+1}/{len(songs)})")

# ------------------------------
# 초기 플레이리스트
songs = scan_media()
if not songs and os.path.exists(PLAYLIST_FILE):
    with open(PLAYLIST_FILE,"r") as f:
        songs = [line.strip() for line in f.readlines() if os.path.exists(line)]

if not songs:
    print("⚠️ 오디오 파일 없음")
    exit(0)

index = 0
play_song(songs[index])
print_status()

# ------------------------------
# USB/CD/DVD 자동 감지 시작
event_handler = MediaHandler()
observer = Observer()
for path in MEDIA_PATHS:
    if os.path.exists(path):
        observer.schedule(event_handler, path, recursive=True)
observer.start()

# ------------------------------
# 카세트 ALSA 입력
try:
    subprocess.Popen(["mpv", f"alsa://{cassette_device}"])
except:
    pass

# ------------------------------
# 키보드 명령 (선택)
import threading
def keyboard_thread():
    global index
    while True:
        cmd = input("명령(← 이전, → 다음, ↑ 볼륨+, ↓ 볼륨-, space 일시정지, r 재개, q 종료): ").strip()
        if cmd == "←":
            index = (index-1)%len(songs)
            play_song(songs[index])
            print_status()
        elif cmd == "→":
            index = (index+1)%len(songs)
            play_song(songs[index])
            print_status()
        elif cmd == "↑":
            subprocess.Popen(["amixer","-D","pulse","sset","Master","5%+"])
        elif cmd == "↓":
            subprocess.Popen(["amixer","-D","pulse","sset","Master","5%-"])
        elif cmd.lower() in ["space"," "]:
            subprocess.Popen(["pkill","-STOP","mpv"])
        elif cmd.lower() in ["r","resume"]:
            subprocess.Popen(["pkill","-CONT","mpv"])
        elif cmd.lower() in ["q","quit","exit"]:
            subprocess.Popen(["pkill","mpv"])
            observer.stop()
            break

threading.Thread(target=keyboard_thread, daemon=True).start()

# ------------------------------
# 무한 루프 유지
try:
    while True:
        time.sleep(1)
except KeyboardInterrupt:
    observer.stop()

observer.join()

# 플레이리스트 저장
with open(PLAYLIST_FILE,"w") as f:
    for s in songs:
        f.write(s+"\n")
EOF

chmod +x "$PLAYER_FILE"

# ------------------------------
# 3️⃣ udiskie 자동 실행 설정 (USB/CD/DVD 감지)
echo "[3/6] udiskie 자동 실행 설정..."
(crontab -l 2>/dev/null; echo "@reboot udiskie -a -t &") | crontab -

# ------------------------------
# 4️⃣ systemd 사용자 서비스 생성
echo "[4/6] systemd 서비스 생성..."
SERVICE_FILE="$HOME/.config/systemd/user/retroplayer_auto.service"
mkdir -p "$(dirname "$SERVICE_FILE")"
cat > "$SERVICE_FILE" << EOF
[Unit]
Description=RETRO Music Player Auto
After=network.target

[Service]
Type=simple
ExecStart=$PLAYER_FILE
Restart=on-failure

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable retroplayer_auto.service

# ------------------------------
echo "[5/6] 완료! 사용자 서비스 등록됨."
echo "[6/6] 설치 완료! 재부팅 후 자동 실행됩니다."
