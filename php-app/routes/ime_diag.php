<?php
/**
 * 极跃输入法真机诊断上报后台
 * POST   /api/ime_diag/report              上报诊断快照
 * GET    /api/ime_diag/latest?token=...&n=20 读取最近报告（JSON）
 * GET    /api/ime_diag/view?id=...&token=... 读取单份报告
 * GET    /api/ime_diag/panel?token=...       浏览器查看面板
 */
declare(strict_types=1);

define('IME_DIAG_TOKEN', 'JYIME_DIAG_2026');
define('IME_DIAG_DIR', dirname(__DIR__) . '/storage/ime_diag');

function imeDiagJson($data, $code = 200) {
    http_response_code($code);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function imeDiagTokenOk(): bool {
    $t = $_GET['token'] ?? ($_SERVER['HTTP_X_IME_DIAG_KEY'] ?? '');
    return is_string($t) && hash_equals(IME_DIAG_TOKEN, $t);
}

function imeDiagFiles(): array {
    if (!is_dir(IME_DIAG_DIR)) return [];
    $fs = glob(IME_DIAG_DIR . '/rep_*.json') ?: [];
    rsort($fs);
    return $fs;
}

function imeDiagLoad(string $file): ?array {
    $raw = @file_get_contents($file);
    if ($raw === false) return null;
    $d = json_decode($raw, true);
    return is_array($d) ? $d : null;
}

function dispatchImeDiag(string $method, array $seg): void {
    $action = $seg[0] ?? '';
    @mkdir(IME_DIAG_DIR, 0755, true);

    if ($action === 'report' && $method === 'POST') {
        $raw = file_get_contents('php://input', false, null, 0, 262144);
        $d = json_decode((string)$raw, true);
        if (!is_array($d)) imeDiagJson(['code' => 400, 'msg' => 'invalid json'], 400);
        $id = date('Ymd_His') . '_' . bin2hex(random_bytes(3));
        $rec = [
            'id' => $id,
            'server_time' => date('Y-m-d H:i:s'),
            'ip' => $_SERVER['REMOTE_ADDR'] ?? '',
            'ua' => substr((string)($_SERVER['HTTP_USER_AGENT'] ?? ''), 0, 240),
            'payload' => $d,
        ];
        $path = IME_DIAG_DIR . '/rep_' . $id . '.json';
        if (@file_put_contents($path, json_encode($rec, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), LOCK_EX) === false) {
            imeDiagJson(['code' => 500, 'msg' => 'write failed'], 500);
        }
        imeDiagJson(['code' => 0, 'msg' => 'ok', 'data' => ['id' => $id, 'server_time' => $rec['server_time']]]);
    }

    if (!imeDiagTokenOk()) imeDiagJson(['code' => 403, 'msg' => 'forbidden'], 403);

    if ($action === 'latest' && $method === 'GET') {
        $n = max(1, min(50, (int)($_GET['n'] ?? 20)));
        $out = [];
        foreach (array_slice(imeDiagFiles(), 0, $n) as $f) {
            $d = imeDiagLoad($f);
            if ($d) $out[] = $d;
        }
        imeDiagJson(['code' => 0, 'data' => $out, 'count' => count($out)]);
    }

    if ($action === 'view' && $method === 'GET') {
        $id = preg_replace('/[^A-Za-z0-9_\-]/', '', (string)($_GET['id'] ?? ''));
        $f = IME_DIAG_DIR . '/rep_' . $id . '.json';
        $d = $id !== '' && is_file($f) ? imeDiagLoad($f) : null;
        if (!$d) imeDiagJson(['code' => 404, 'msg' => 'not found'], 404);
        imeDiagJson(['code' => 0, 'data' => $d]);
    }

    if ($action === 'panel' && $method === 'GET') {
        header('Content-Type: text/html; charset=utf-8');
        header('Cache-Control: no-store');
        $token = htmlspecialchars(IME_DIAG_TOKEN, ENT_QUOTES);
        echo <<<HTML
<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>极跃输入法 · 真机诊断后台</title>
<style>
body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;background:#f4f7fb;color:#1d2430;margin:0;padding:16px}
h1{font-size:20px;margin:0 0 4px} .sub{color:#6b7688;font-size:12px;margin-bottom:14px}
.card{background:#fff;border-radius:12px;padding:14px;margin-bottom:12px;box-shadow:0 1px 4px rgba(0,0,0,.06)}
.t{font-size:14px;font-weight:600;margin-bottom:6px} .m{font-size:12px;color:#6b7688}
pre{background:#f7f9fc;border:1px solid #e6ebf2;border-radius:8px;padding:10px;overflow:auto;font-size:11px;line-height:1.5;white-space:pre-wrap;word-break:break-all;max-height:420px}
.bad{color:#d93025} .ok{color:#1a8a3c} a{color:#2563eb;text-decoration:none}
</style></head><body>
<h1>极跃输入法 · 真机诊断后台</h1>
<div class="sub">自动每 10 秒刷新 · <a href="/api/ime_diag/panel?token=$token">本页</a></div>
<div id="list">加载中…</div>
<script>
const TOK='$token';
async function load(){
 const r=await fetch('/api/ime_diag/latest?token='+TOK+'&n=12',{cache:'no-store'});
 const j=await r.json();
 const box=document.getElementById('list');
 if(!j.data||!j.data.length){box.textContent='暂无上报';return;}
 box.innerHTML=j.data.map(x=>{
   const p=x.payload||{},hs=p.host_signature||{},as=p.appex_signature||{};
   const hb=hs.binary||{},ab=as.binary||{},hp=hs.provision||{};
   const yn=v=>v?'是':'否';
   return '<div class="card"><div class="t">'+x.server_time+' · '+esc(p.role||'?')+' · '+esc(p.event||'?')+'</div>'+
   '<div class="m">ID '+esc(x.id)+' · IP '+esc(x.ip)+' · '+esc(p.device||'')+' iOS '+esc(p.os_version||'')+
   ' · 宿主 '+esc(p.bundle_id||'')+' · Team '+esc((hp.team_identifier||[]).join(',')||'未取到')+
   ' · 宿主已签 '+yn(hb.has_lc_code_signature)+' · 扩展已签 '+yn(ab.has_lc_code_signature)+'</div>'+
   '<pre>'+esc(JSON.stringify(p,null,2))+'</pre></div>';
 }).join('');
}
function esc(s){return String(s==null?'':s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));}
load();setInterval(load,10000);
</script></body></html>
HTML;
        exit;
    }

    imeDiagJson(['code' => 404, 'msg' => '接口不存在'], 404);
}
