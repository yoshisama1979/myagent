<?php
declare(strict_types=1);

/*
 * テキストダッシュボード（site/todo-board/）の「止まっているサービス」の受け口。読み取り専用。
 *
 *   依頼＝便 M-20261208T161130-management-6ac2ac（2026-12-08 社長ご決定）
 *
 *   ★判定はここに書かない★ 「どれが止まっているか・いつからか」は bin/uptime-check.py が持つ（テストはあちら）。
 *     ここは、見回りが書いた記録（data/management/uptime/state.json）を画面用に読ませるだけ。
 *     外のサイトを叩くのは cron の見回りで、このファイルは叩かない（画面を開いても通信は増えない）。
 *   ★見回りがまだ始まっていないときは「無効」を返す★ ＝画面は何も出さない（エラーも「正常」も出さない）。
 *   認証: なし（網境界＝Tailscale。data.php と同じ前提）。返すのはサービス名と止まった時刻だけ。
 */

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');

const JSON_OPT = JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES;
$ROOT  = realpath(__DIR__ . '/../../..');
$STATE = $ROOT . '/data/management/uptime/state.json';

if (!is_file($STATE)) {
    echo json_encode(['ok' => true, 'enabled' => false], JSON_OPT);
    exit;
}
$cmd  = ['timeout', '20', 'python3', $ROOT . '/bin/uptime-check.py', 'board'];
$proc = @proc_open($cmd, [1 => ['pipe', 'w'], 2 => ['pipe', 'w']], $pipes, $ROOT);
if (!is_resource($proc)) {
    echo json_encode(['ok' => false, 'enabled' => true, 'error' => '生存確認の記録を読む処理を起動できませんでした'], JSON_OPT);
    exit;
}
$out = stream_get_contents($pipes[1]); fclose($pipes[1]); fclose($pipes[2]);
proc_close($proc);
$j = json_decode((string)$out, true);
if (!is_array($j)) {
    echo json_encode(['ok' => false, 'enabled' => true, 'error' => '生存確認の記録を読めませんでした'], JSON_OPT);
    exit;
}
echo json_encode($j + ['enabled' => true], JSON_OPT);
