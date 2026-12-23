<?php
/**
 * 统一入口 / 前端控制器
 * 所有 /api/* 请求由此分发；静态文件由 public/ 提供。
 * Apache 用 .htaccess 重写，Nginx 用 docs/nginx.conf 里的 try_files。
 */
declare(strict_types=1);
mb_internal_encoding('UTF-8');
date_default_timezone_set('Asia/Shanghai');
header('X-Powered-By: IPA-Verify-PHP');

require_once __DIR__ . '/config.php';
require_once __DIR__ . '/lib/Db.php';
require_once __DIR__ . '/lib/Util.php';
require_once __DIR__ . '/lib/Auth.php';
require_once __DIR__ . '/lib/CardTypes.php';
require_once __DIR__ . '/lib/MemberConfig.php';
require_once __DIR__ . '/lib/MemberLib.php';

$C = require __DIR__ . '/config.php';
$GLOBALS['CFG'] = $C;
Db::init($C);

/* ---------- 响应工具 ---------- */
function jout($data, $code = 200) {
    http_response_code($code);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}
function ok($data = null, $msg = 'ok') { jout(['code' => 0, 'msg' => $msg, 'data' => $data]); }
function bad($msg, $http = 400, $code = null) { jout(['code' => $code ?? $http, 'msg' => $msg], $http); }

/* ---------- 解析路由 ---------- */
$uri = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
$uri = rawurldecode($uri);
$method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');

// 支持 /index.php/api/... 也支持重写后的 /api/...
$path = $uri;
if (strpos($path, '/index.php') === 0) {
    $path = substr($path, strlen('/index.php'));
}
$path = '/' . trim($path, '/');

// 公开：验证插件 dylib 下载（壳 App 本地内置被重签剔除时兜底）
// 只返回固定文件 public/VerifyPlugin.dat，不接受任意路径，防止任意文件读取
if ($path === '/api/plugin/dylib' && ($method === 'GET' || $method === 'HEAD')) {
    $f = __DIR__ . '/public/VerifyPlugin.dat';
    if (is_file($f) && filesize($f) > 1000) {
        header('Content-Type: application/octet-stream');
        header('Content-Length: ' . filesize($f));
        header('Content-Disposition: attachment; filename="VerifyPlugin.dylib"');
        header('X-Plugin-Version: 1.0.0');
        readfile($f);
        exit;
    }
    http_response_code(404);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(['code' => 404, 'msg' => '插件文件不存在'], JSON_UNESCAPED_UNICODE);
    exit;
}

// 静态资源：直接透传 public/ 下的文件（健康检查除外）
if (strpos($path, '/api/') !== 0 && $path !== '/health') {
    serveStatic($path);
}

if ($path === '/health') {
    ok(['ok' => true, 'time' => Util::now(), 'version' => '1.0.0-php']);
}

/* ---------- API 分发 ---------- */
if (strpos($path, '/api/') === 0) {
    $rest = substr($path, 5); // 去掉 api/
    $seg = explode('/', trim($rest, '/'));
    $mod = $seg[0] ?? '';
    $sub = $seg[1] ?? '';

    if ($mod === 'verify' || $mod === 'heartbeat' || $mod === 'announcement') {
        require __DIR__ . '/routes/verify.php';
        dispatchVerify($mod, $method, $sub, array_slice($seg, 1));
    } elseif ($mod === 'admin') {
        require __DIR__ . '/routes/admin.php';
        dispatchAdmin($method, array_slice($seg, 1));
    } elseif ($mod === 'member') {
        require __DIR__ . '/routes/members.php';
        dispatchMember($method, array_slice($seg, 1));
    } elseif ($mod === 'super') {
        require __DIR__ . '/routes/super.php';
        dispatchSuper($method, array_slice($seg, 1));
    }
    bad('接口不存在', 404);
}

bad('页面不存在', 404);

/* ---------- 静态文件服务 ---------- */
function serveStatic($path) {
    $public = __DIR__ . '/public';
    // 手机与电脑共用同一套完整后台 index.html + app.js（功能 100% 一致），
    // 由 mobile.css 的媒体查询负责手机端布局（侧栏→底部导航、白色主题）。
    if ($path === '/' || $path === '' || $path === '/index.html' || $path === '/m.html') {
        header('Vary: User-Agent');
        $path = '/index.html';
    }
    $file = realpath($public . $path);
    $root = realpath($public);
    if ($file && $root && strpos($file, $root) === 0 && is_file($file)) {
        $ext = strtolower(pathinfo($file, PATHINFO_EXTENSION));
        $types = [
            'html'=>'text/html; charset=utf-8', 'css'=>'text/css; charset=utf-8',
            'js'=>'application/javascript; charset=utf-8', 'json'=>'application/json; charset=utf-8',
            'png'=>'image/png', 'jpg'=>'image/jpeg', 'svg'=>'image/svg+xml',
            'ico'=>'image/x-icon', 'txt'=>'text/plain; charset=utf-8',
        ];
        header('Content-Type: ' . ($types[$ext] ?? 'application/octet-stream'));
        // 后台页面/静态资源缓存 12 小时（43200 秒）；API 走上面的分发，不受此影响
        if (in_array($ext, ['html','css','js'], true)) {
            header('Cache-Control: public, max-age=43200');
            header('Expires: ' . gmdate('D, d M Y H:i:s', time() + 43200) . ' GMT');
        }
        readfile($file);
        exit;
    }
    // 会员中心直接访问
    if ($path === '/member' || $path === '/member.html' && !is_file(__DIR__ . '/public/member.html')) {
        header('Location: /member.html'); exit;
    }
    bad('页面不存在', 404);
}
