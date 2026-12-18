# -*- coding: utf-8 -*-
"""特別内覧会の案内映像：高品質ナレーション(mp3)を作るスクリプト。
Windows の make_voice.bat から実行します（Python が入っていれば自動で必要部品を入れます）。
できあがる voice.zip を Claude に添付してください。"""
import asyncio, json, os, sys, zipfile
try:
    import edge_tts
    from mutagen.mp3 import MP3
except ImportError:
    os.system('"%s" -m pip install --quiet edge-tts mutagen' % sys.executable)
    import edge_tts
    from mutagen.mp3 import MP3

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, '..', 'event', 'script.json')
if not os.path.exists(SCRIPT):
    SCRIPT = os.path.join(HERE, 'script.json')
OUT = os.path.join(HERE, 'voice')
VOICE = 'ja-JP-NanamiNeural'   # 明るく自然な若い女性の声
RATE = '-4%'                   # 少しゆっくり（聞き取りやすさ）
PITCH = '+6Hz'                 # ほんの少し明るく

async def main():
    os.makedirs(OUT, exist_ok=True)
    cues = json.load(open(SCRIPT, encoding='utf-8'))
    dur = {}
    for key, v in cues.items():
        f = os.path.join(OUT, key + '.mp3')
        await edge_tts.Communicate(v['text'], VOICE, rate=RATE, pitch=PITCH).save(f)
        dur[key] = int(round(MP3(f).info.length * 1000))
        print(key, dur[key], 'ms', v['subtitle'])
    json.dump(dur, open(os.path.join(OUT, 'durations.json'), 'w'), indent=1)
    z = os.path.join(HERE, 'voice.zip')
    with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED) as zf:
        for n in sorted(os.listdir(OUT)):
            zf.write(os.path.join(OUT, n), n)
    print('\n完成：', z)

asyncio.run(main())
