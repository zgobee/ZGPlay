from pathlib import Path
from urllib.parse import quote
import subprocess,sys,tempfile
js = Path('Web/player.js').read_text()
bookmark = 'javascript:' + quote(' '.join(l.strip() for l in js.splitlines()),safe="()!,=;:._-'")
if len(sys.argv)>1:
    Path(sys.argv[1]).write_text(bookmark)
    sys.exit()
# Local fixture only. Replace the page origin for this standalone test.
code=js.replace("location.", "fixture.")
page="""<!doctype html><meta charset=utf-8><body><div class="ad-showing" id="movie_player"><video></video><button disabled class="ytp-skip-ad-button" onclick="window.hits++">skip</button></div><ytm-ad-slot-renderer>ad</ytm-ad-slot-renderer>
<script>
const fixture = {protocol:'https:',hostname:'example.com'};
window.hits=0;window.routed=false;
document.querySelector('video').webkitShowPlaybackTargetPicker=()=>window.routed=true;
const verify=(ok,msg)=>{if(!ok)throw Error(msg)};
const start=()=>{""" + code + """};
start();
verify(!document.querySelector('#zgplay-mini'),'foreign domain');
fixture.hostname='m.youtube.com';
start();start();
verify(document.querySelectorAll('#zgplay-mini').length===1 && !hits,'duplicate or disabled');
let [air,skip,closePanel]=document.getElementById('zgplay-mini').shadowRoot.querySelectorAll('button');
air.click();verify(routed,'route');
skip.click();document.querySelector('button').disabled=false;
setTimeout(()=>{verify(hits===0,'disable');skip.click()},900);
setTimeout(()=>{
verify(hits===1,'skip');
verify(!document.querySelector('ytm-ad-slot-renderer').getClientRects().length,'hide');
closePanel.click();verify(!document.getElementById('zgplay-mini') && document.querySelector('ytm-ad-slot-renderer').getClientRects().length,'restore');
document.body.textContent='fixture-ok';
},2200);
</script>"""
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/'test.html'
    f.write_text(page)
    chrome='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
    result=subprocess.run([chrome,'--headless','--disable-gpu','--no-first-run','--user-data-dir='+tmp+'/profile','--virtual-time-budget=4000','--dump-dom',f.as_uri()],capture_output=True,text=True,timeout=45)
    assert '<body>fixture-ok</body>' in result.stdout,(result.stderr[-800:],result.stdout[-300:])
print('Local fixture passed')
