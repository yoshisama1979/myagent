<?php
/*
 * GitHub からの通知（Webhook）を受けて、自動反映を動かす。
 * このファイルだけを公開フォルダの直下に置く（リポジトリからは上がらない＝人が1回だけ置く）。
 * 秘密の値は書かない。合言葉は、公開フォルダの外の site.conf から読む。
 */
$base = 'CHANGE_ME'; // deploy.sh と site.conf を置いたフォルダ。例: /home/<user>/deploy/<site>

function finish($code, $text)
{
    http_response_code($code);
    header('Content-Type: text/plain; charset=UTF-8');
    echo $text . "\n";
    exit;
}

function conf_value($file, $key)
{
    $lines = is_readable($file) ? file($file, FILE_IGNORE_NEW_LINES) : false;
    if ($lines === false) {
        return '';
    }
    foreach ($lines as $line) {
        if (strpos($line, $key . '=') === 0) {
            return rtrim(substr($line, strlen($key) + 1), "\r");
        }
    }
    return '';
}

if (!isset($_SERVER['REQUEST_METHOD']) || $_SERVER['REQUEST_METHOD'] !== 'POST') {
    finish(405, 'method not allowed');
}
$secret = conf_value($base . '/site.conf', 'WEBHOOK_SECRET');
$branch = conf_value($base . '/site.conf', 'BRANCH');
if (strlen($secret) < 32 || $branch === '') {
    finish(500, 'not configured');
}

// GitHub の上限は 25MB。申告された長さを信じず、実際に読んだ長さで断る
$max = 26214400;
$length = isset($_SERVER['CONTENT_LENGTH']) ? (int) $_SERVER['CONTENT_LENGTH'] : 0;
$payload = $length > $max ? '' : (string) file_get_contents('php://input', false, null, 0, $max + 1);
if ($length > $max || strlen($payload) > $max) {
    finish(413, 'too large');
}
$given = isset($_SERVER['HTTP_X_HUB_SIGNATURE_256']) ? (string) $_SERVER['HTTP_X_HUB_SIGNATURE_256'] : '';
if (!hash_equals('sha256=' . hash_hmac('sha256', $payload, $secret), $given)) {
    finish(401, 'invalid signature');
}

$event = isset($_SERVER['HTTP_X_GITHUB_EVENT']) ? $_SERVER['HTTP_X_GITHUB_EVENT'] : '';
if ($event === 'ping') {
    finish(200, 'pong');
}
if ($event !== 'push') {
    finish(202, 'ignored event');
}
$data = json_decode($payload, true);
if (!is_array($data) || !isset($data['ref'])) {
    finish(400, 'bad payload (set Content type to application/json)');
}
if ($data['ref'] !== 'refs/heads/' . $branch || !empty($data['deleted'])) {
    finish(202, 'ignored branch');
}
if (!function_exists('exec')) {
    finish(500, 'exec is disabled (use cron instead)');
}

// GitHub は約10秒で待つのをやめるが、反映は最後まで続ける
ignore_user_abort(true);
@set_time_limit(0);
$out = array();
$rc = 1;
exec('/bin/sh ' . escapeshellarg($base . '/deploy.sh') . ' run 2>&1 </dev/null', $out, $rc);
// 中身（ファイル名など）は返さない。詳しくはサーバーの deploy.log と知らせを見る
if ($rc === 0) {
    finish(200, 'ok');
}
finish(500, $rc === 2 ? 'stopped' : 'failed');
