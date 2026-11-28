<?php
declare(strict_types=1);
/*
 * ブログ既存記事の改善の一覧（社長が「何を・何のために・どう変えたか」を見る入口）。
 *   2026-11-28 社長ご指摘「変更された後の記事を読んだだけでは判断がしづらい」。
 *
 * ★ここは中身を作らない★ 集計と HTML は bin/blog-improve-index.py（テストがあるのはあちら）。
 *   開かれるたびに呼ぶ＝生成し忘れで古くなる一覧を作らない（増えるのは週1回・ファイル約30個）。
 * 認証: なし（網境界＝Tailscale）。読み取りのみ。
 * ?client=ycom（既定 ycom）。英小文字・数字・ハイフン以外は受け付けない。
 */
header('Content-Type: text/html; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');

$client = (string)($_GET['client'] ?? 'ycom');
if (!preg_match('/^[a-z0-9][a-z0-9-]{0,40}$/', $client)) {
    http_response_code(400);
    echo '<!doctype html><meta charset="utf-8"><p>client の指定が正しくありません。</p>';
    exit;
}
$root = realpath(__DIR__ . '/../../..');
$proc = @proc_open(['timeout', '30', 'python3', $root . '/bin/blog-improve-index.py', $client],
                   [1 => ['pipe', 'w'], 2 => ['pipe', 'w']], $pipes, $root);
$out = '';
if (is_resource($proc)) {
    $out = (string)stream_get_contents($pipes[1]);
    fclose($pipes[1]); fclose($pipes[2]);
    proc_close($proc);
}
if ($out === '') {
    http_response_code(503);
    echo '<!doctype html><meta charset="utf-8"><p>⚠️ 一覧を作れませんでした（0件ではなく、作る処理が応答していません）。</p>';
    exit;
}
echo $out;
