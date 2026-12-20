# Renders faradayos-boot.html to 1920x1080 PNG frames at 30 fps by stepping the animation's clock one frame at
# a time in headless Chrome (exact frames, no dropped or doubled ones). The vignette and replay hint are hidden
# so the frames are pure black around the logo.
#   pip install playwright      (uses an installed Chrome; set CHROME=/path/to/chrome if it isn't /usr/bin/google-chrome)
#   python3 capture.py frames 10.8
#   python3 make_frames.py frames ../../profile/airootfs/usr/share/plymouth/themes/faraday
import asyncio, os, pathlib, sys
from playwright.async_api import async_playwright

HERE = pathlib.Path(__file__).resolve().parent
OUT, DUR, FPS = pathlib.Path(sys.argv[1]).resolve(), float(sys.argv[2]), 30

def capture_page():
    s = (HERE / 'faradayos-boot.html').read_text()
    s = s.replace('</head>', '''<script>
window.__t=0; window.requestAnimationFrame=function(){return 0}; performance.now=function(){return window.__t};
</script>
<style>#bg,#hint{display:none!important} body{background:#000!important;cursor:default}</style>
</head>''', 1)
    s = s.replace('</body>', '''<script>
window.__render=function(ms){window.__t=ms; document.getAnimations().forEach(function(a){a.pause();a.currentTime=ms}); frame(ms);};
</script>
</body>''', 1)
    p = OUT / '_capture.html'
    p.write_text(s)
    return p

async def main():
    OUT.mkdir(parents=True, exist_ok=True)
    page_file = capture_page()
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path=os.environ.get('CHROME', '/usr/bin/google-chrome'), args=['--no-sandbox'])
        pg = await b.new_page(viewport={'width': 1920, 'height': 1080})
        await pg.goto(page_file.as_uri())
        await pg.wait_for_function('document.body.classList.contains("play")')
        await pg.evaluate("Promise.all([document.fonts.load('italic 200 40px \"Exo 2\"'), document.fonts.load('800 200px FaradayDisplay')])")
        n = int(DUR * FPS)
        for i in range(n):
            await pg.evaluate(f'__render({i * 1000 / FPS})')
            await pg.screenshot(path=str(OUT / f'f{i:04d}.png'))
        await b.close()
    page_file.unlink()
    print(n, 'frames')

asyncio.run(main())
