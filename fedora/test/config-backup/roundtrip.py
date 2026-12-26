import json,os,shutil,subprocess,zipfile,sys
FC='/home/claude/faradayos/fedora/quickshell/overlay/usr/bin/faraday-config'
def home(n):
    h=f'/tmp/rt/{n}'; shutil.rmtree(h,ignore_errors=True); os.makedirs(h+'/.config/ryoku'); os.makedirs(h+'/Pictures/Wallpapers'); os.makedirs(h+'/.local/state'); return h
def env(h): 
    e={k:v for k,v in os.environ.items() if not k.startswith('XDG')}; e.update(HOME=h,USER=os.path.basename(h),PATH='/tmp/bin:/usr/bin:/bin'); return e
def w(h,p,c):
    p=h+'/'+p; os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'w' if isinstance(c,str) else 'wb').write(c)
def fc(h,*a):
    r=subprocess.run([sys.executable,FC,*a],env=env(h),capture_output=True,text=True); 
    if r.stderr: print('STDERR',r.stderr[-600:])
    return json.loads(r.stdout)
def j(h,p): return json.load(open(f'{h}/{p}'))
A,B=home('auroraA'),home('auroraB'); img=open('/home/claude/faradayos/fedora/quickshell/overlay/usr/share/faraday/brand/wall.webp','rb').read()
w(A,'Pictures/Wallpapers/leopard.webp',img); w(A,'.local/state/ryoku-wallpaper',A+'/Pictures/Wallpapers/leopard.webp')
w(A,'.config/ryoku/shell.json',json.dumps({"bar":{"position":"bottom","height":44},"dock":{"pinned":["steam"]},"weatherLocation":"Cleveland","language":"en"}))
w(A,'.config/ryoku/launcher.json',json.dumps({"columns":7}))
w(A,'.config/ryoku/plugins.json',json.dumps({"weather":{"apiKey":"SEKRIT1","unit":"C"}}))
w(A,'.config/ryoku/desktop.json',json.dumps({"desktop":{"appearance":{"gaps":13},"env":[{"key":"MY_API_TOKEN","value":"SEKRIT2"},{"key":"EDITOR","value":"vim"}],"autostart":[{"command":"syncthing"}],"keybinds":[{"keys":"Super+B","command":"firefox"}],"input":{"kbLayout":"au","repeatRate":33}}}))
w(A,'.config/niri/user.kdl','// mine\nspawn-at-startup "discord"\n'); w(A,'.config/kitty/kitty.conf','font_size 13\n'); w(A,'.config/fish/config.fish','set -x TOKEN SEKRIT3')
w(B,'.config/ryoku/shell.json',json.dumps({"bar":{"position":"top"},"weatherLocation":"Perth"})); w(B,'.config/kitty/kitty.conf','font_size 9\n'); w(B,'.config/ryoku/desktop.json',json.dumps({"desktop":{"appearance":{"gaps":2},"input":{"kbLayout":"us"}}}))
w(B,'Pictures/Wallpapers/old.webp',img[:-1]); w(B,'.local/state/ryoku-wallpaper',B+'/Pictures/Wallpapers/old.webp')
b=fc(A,'backup'); print(b); z=zipfile.ZipFile(b['path']); print(z.namelist())
blob=b''.join(z.read(n) for n in z.namelist()); T=lambda n,c: print(('PASS ' if c else 'FAIL ')+n)
T('no secrets in the zip',b'SEKRIT' not in blob); T('no temp setup left behind',not [d for d in os.listdir(A+'/.config/ryoku/rices') if not d.startswith('.')] if os.path.isdir(A+'/.config/ryoku/rices') else True)
os.makedirs(B+'/Downloads'); p=shutil.copy(b['path'],B+'/Downloads/'); print(fc(B,'recent')); print(fc(B,'check',p))
before={f:open(f'{B}/.config/{f}').read() for f in('ryoku/shell.json','ryoku/desktop.json','kitty/kitty.conf')}
print(fc(B,'apply',p)); s,d=j(B,'.config/ryoku/shell.json'),j(B,'.config/ryoku/desktop.json')
def find(x,k):
    if isinstance(x,dict):
        if k in x: return x[k]
        for v in x.values():
            r=find(v,k)
            if r is not None: return r
T('bar moved',s['bar']['position']=='bottom'); T('own weather city kept',s['weatherLocation']=='Perth'); T('gaps',find(d,'gaps')==13); T('shortcuts','firefox' in json.dumps(d)); T('startup apps','syncthing' in json.dumps(d)); T('own keyboard kept',find(d,'kbLayout')=='us')
T('terminal','13' in open(B+'/.config/kitty/kitty.conf').read()); T('niri','discord' in open(B+'/.config/niri/user.kdl').read())
wn=open(B+'/wall.now').read().strip(); T('wallpaper set and identical '+wn,open(wn,'rb').read()==img)
print(fc(B,'undo'))
for f,c in before.items():
    now=open(f'{B}/.config/{f}').read(); T('undo '+f, now==c)
T('undo removes new niri file',not os.path.exists(B+'/.config/niri/user.kdl')); T('undo wallpaper',open(B+'/wall.now').read().strip().endswith('old.webp')); print(fc(B,'undo'))
# hostile zips
def mk(n,f,**k):
    q=f'/tmp/rt/{n}.zip'
    with zipfile.ZipFile(q,'w') as o:
        for i in z.namelist(): o.writestr(i,f(i,z.read(i)))
        for i,c in k.get('add',{}).items(): o.writestr(i,c)
    return q
same=lambda i,c:c
for n,q in {'traversal':mk('a',same,add={'setup/../../../evil':'x'}),'fish':mk('b',same,add={'apps/fish/config.fish':'x'}),'abs':mk('c',same,add={'/etc/x':'x'}),
  'asset':mk('d',lambda i,c: c.replace(b'"wallpaper": "wall.webp"',b'"wallpaper": "../../../etc/passwd"') if i.endswith('rice.json') else c),
  'newer':mk('e',lambda i,c: c.replace(b'"format": 1',b'"format": 9')),'junk':mk('f',lambda i,c:b'{' if i.endswith('rice.json') else c)}.items(): T('refused: '+n+' -> '+fc(B,'check',q).get('error','NOT REFUSED'),'error' in fc(B,'apply',q))
open('/tmp/rt/x.zip','w').write('hi'); T('refused: not a zip','error' in fc(B,'check','/tmp/rt/x.zip'))
