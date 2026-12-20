from __future__ import annotations

import secrets

DOWNLOAD_URL = "https://github.com/IgorShorokhov/zen-flip-clock/releases/latest"

PAGE = """<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex">
<title>ZenFlip: привязка телефона</title>
<style nonce="%(nonce)s">
:root{color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#000;color:#f2f2f0;font:18px/1.5 system-ui,sans-serif;padding:24px}
main{width:100%%;max-width:420px}
h1{font-size:28px;line-height:1.2;font-weight:500;margin:0 0 12px}
p{margin:0 0 20px;color:#b4b4bc}
a,button{display:block;width:100%%;min-height:56px;border:0;border-radius:28px;padding:14px 20px;margin:0 0 12px;font:inherit;font-weight:500;text-align:center;text-decoration:none;cursor:pointer;background:#1a1a1f;color:#f2f2f0}
#open{background:#8ea4ff;color:#0a0a0d}
a:focus-visible,button:focus-visible{outline:3px solid #f2f2f0;outline-offset:3px}
#plain{background:none;color:#8ea4ff}
[hidden]{display:none}
</style>
</head>
<body>
<main>
<div id="good" hidden>
<h1>Привязать ZenFlip</h1>
<p>Нажмите кнопку на том телефоне, где стоит приложение. Если оно не открылось, скопируйте ссылку и вставьте её в ZenFlip: Settings, раздел Planner. Ссылка сработает один раз.</p>
<a id="open">Открыть в ZenFlip</a>
<button id="copy" type="button">Скопировать ссылку</button>
<a id="plain" href="%(download)s" rel="noreferrer">Скачать приложение</a>
</div>
<div id="bad">
<h1>Ссылка неполная</h1>
<p>В адресе нет кода привязки. Откройте ссылку целиком или попросите новую.</p>
</div>
</main>
<script nonce="%(nonce)s">
const token=location.hash.slice(1)
if(/^zfl_[A-Za-z0-9_-]{32}$/.test(token)){
  document.getElementById('good').hidden=false
  document.getElementById('bad').hidden=true
  const link=location.href
  document.getElementById('open').href='zenflip://pair?link='+encodeURIComponent(link)
  const copy=document.getElementById('copy')
  copy.onclick=async()=>{
    try{await navigator.clipboard.writeText(link);copy.textContent='Скопировано'}
    catch(e){copy.textContent='Скопируйте адрес из строки браузера'}
  }
}
</script>
</body>
</html>
"""


def render() -> tuple[str, str]:
    nonce = secrets.token_urlsafe(16)
    policy = f"default-src 'none'; style-src 'nonce-{nonce}'; script-src 'nonce-{nonce}'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    return PAGE % {"nonce": nonce, "download": DOWNLOAD_URL}, policy
