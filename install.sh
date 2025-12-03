#!/bin/bash

# ------------------------------
# 1️⃣ 필수 패키지 설치
echo "[1/4] 필수 패키지 설치 중..."
sudo apt update
sudo apt install -y mpv ffmpeg python3-pip udev alsa-utils udiskie fonts-vt323 python3-pyqt6
pip3 install mutagen

# ------------------------------
# 2️⃣ Python 심플 UI 코드 생성
echo "[2/4] Python RETRO Music Player 심플 UI 코드 생성 중..."
RETRO_FILE="/usr/local/bin/retro_player_simple.py"
sudo tee "$RETRO_FILE" > /dev/null << 'EOF'
#!/usr/bin/env python3
import os, subprocess, sys
from mutagen import File
from mutagen.id3 import ID3
from PyQt6 import QtWidgets, QtCore

MEDIA_PATHS = ["/media", "/mnt", "/cdrom"]
EXT = (".mp3", ".flac", ".wav", ".ogg")
PLAYLIST_FILE = os.path.expanduser("~/.retro_playlist.txt")

songs = []
for root in MEDIA_PATHS:
    for path, _, files in os.walk(root):
        for f in files:
            if f.lower().endswith(EXT):
                songs.append(os.path.join(path,f))

# 카세트 ALSA 입력
cassette_device = "hw:1,0"
try:
    subprocess.Popen(["mpv", f"alsa://{cassette_device}"])
except:
    pass

if not songs and os.path.exists(PLAYLIST_FILE):
    with open(PLAYLIST_FILE,"r") as f:
        songs = [line.strip() for line in f.readlines() if os.path.exists(line)]

if not songs:
    print("오디오 파일 없음")
    sys.exit(0)

def play_song(path):
    subprocess.Popen(["pkill","mpv"])
    subprocess.Popen(["mpv","--fs",path])

play_song(songs[0])

class RetroPlayer(QtWidgets.QWidget):
    def __init__(self, playlist):
        super().__init__()
        self.playlist = playlist
        self.index = 0
        self.setWindowTitle("RETRO Music Player OS")
        self.showFullScreen()
        self.setStyleSheet("background-color:black; color:#00FF00; font-family:'VT323';")
        layout = QtWidgets.QVBoxLayout()
        layout.setAlignment(QtCore.Qt.AlignmentFlag.AlignCenter)

        self.title = QtWidgets.QLabel("제목")
        self.title.setStyleSheet("font-size:28px;")
        layout.addWidget(self.title, alignment=QtCore.Qt.AlignmentFlag.AlignCenter)

        self.artist = QtWidgets.QLabel("가수")
        self.artist.setStyleSheet("font-size:20px;")
        layout.addWidget(self.artist, alignment=QtCore.Qt.AlignmentFlag.AlignCenter)

        self.album = QtWidgets.QLabel("앨범")
        self.album.setStyleSheet("font-size:16px;")
        layout.addWidget(self.album, alignment=QtCore.Qt.AlignmentFlag.AlignCenter)

        self.progress = QtWidgets.QProgressBar()
        self.progress.setStyleSheet("QProgressBar::chunk {background-color: #00FF00;}")
        self.progress.setFixedWidth(600)
        layout.addWidget(self.progress, alignment=QtCore.Qt.AlignmentFlag.AlignCenter)

        self.setLayout(layout)
        self.load_song(self.playlist[self.index])

        self.timer = QtCore.QTimer()
        self.timer.timeout.connect(self.update_progress)
        self.timer.start(500)

    def load_song(self, song):
        audio = File(song)
        try:
            tags = ID3(song)
        except:
            tags = {}
        self.title.setText(str(tags.get("TIT2", ["Unknown"])[0]))
        self.artist.setText(str(tags.get("TPE1", ["Unknown"])[0]))
        self.album.setText(str(tags.get("TALB", ["Unknown"])[0]))
        self.length = audio.info.length if audio.info else 100
        self.progress.setMaximum(int(self.length))
        self.progress.setValue(0)
        play_song(song)
        with open(PLAYLIST_FILE,"w") as f:
            for s in self.playlist:
                f.write(s+"\n")

    def update_progress(self):
        self.progress.setValue(min(self.progress.value()+0.5,int(self.length)))

    def keyPressEvent(self, event):
        if event.key() == QtCore.Qt.Key.Key_Right:
            self.index = (self.index+1)%len(self.playlist)
            self.load_song(self.playlist[self.index])
        elif event.key() == QtCore.Qt.Key.Key_Left:
            self.index = (self.index-1)%len(self.playlist)
            self.load_song(self.playlist[self.index])
        elif event.key() == QtCore.Qt.Key.Key_Up:
            subprocess.Popen(["amixer","-D","pulse","sset","Master","5%+"])
        elif event.key() == QtCore.Qt.Key.Key_Down:
            subprocess.Popen(["amixer","-D","pulse","sset","Master","5%-"])
        elif event.key() == QtCore.Qt.Key.Key_Space:
            subprocess.Popen(["pkill","-STOP","mpv"])
        elif event.key() == QtCore.Qt.Key.Key_Escape:
            sys.exit(0)

app = QtWidgets.QApplication(sys.argv)
player = RetroPlayer(songs)
player.show()
sys.exit(app.exec())
EOF

sudo chmod +x "$RETRO_FILE"

# ------------------------------
# 3️⃣ systemd 서비스 생성
echo "[3/4] systemd 서비스 생성 중..."
SERVICE_FILE="/etc/systemd/system/retroplayer.service"
sudo tee "$SERVICE_FILE" > /dev/null << EOF
[Unit]
Description=RETRO Music Player OS (Simple UI)
After=network.target

[Service]
Type=simple
User=$(whoami)
ExecStart=/usr/bin/python3 $RETRO_FILE
Restart=on-failure
Environment=DISPLAY=:0

[Install]
WantedBy=graphical.target
EOF

# ------------------------------
# 4️⃣ 서비스 활성화 및 시작
echo "[4/4] 서비스 활성화 및 시작..."
sudo systemctl daemon-reload
sudo systemctl enable retroplayer.service
sudo systemctl start retroplayer.service

echo "✅ 설치 완료! 재부팅 후 자동으로 RETRO Music Player OS (심플 UI)가 실행됩니다."
