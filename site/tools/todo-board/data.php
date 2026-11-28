<?php
declare(strict_types=1);

/*
 * テキストダッシュボード（site/todo-board/）のデータの受け口。読み取り専用。
 *
 *   依頼＝便 M-20261128T092921-management-138d1e（社長ご依頼 2026-11-28）
 *
 *   ★判定はここに書かない★ 「どれが期限切れか・何日過ぎたか・どの順か」は bin/todo-board.py が持つ
 *     （テストがあるのはあちら）。ここは ①5分のキャッシュ ②失敗時に古い版を「古い」と明示して返す だけ。
 *   ★API トークンをブラウザに出さない★ 取得は bin/todo-board.py → bin/hana-api.sh がサーバー側で行う。
 *     このファイルはトークンを読まないし、返す JSON にも入らない。
 *   認証: なし（網境界＝Tailscale。site/tools/office/status.php と同じ前提）。
 *     ⚠️ 返す JSON にはプロジェクト名・ToDo の題（顧客名を含む）が入る＝外部公開しないこと。
 *   キャッシュ: data/office/todo-board.json（git 外）。
 *
 *   ?refresh=1 … 画面の「更新」ボタン。連打で hana-tools を叩かないよう、前回取得から 30秒は使い回す。
 */

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');

const TTL          = 300;   // 5分ごとに取り直す
const MIN_REFRESH  = 30;    // 手動更新の最短間隔（秒）
const BUILD_TIMEOUT = 100;  // todo-board.py を待つ上限（秒）
const JSON_OPT = JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES;

$ROOT  = realpath(__DIR__ . '/../../..');
$CACHE = $ROOT . '/data/office/todo-board.json';
$now   = time();

/** キャッシュを読む。壊れていれば null（＝取り直す）。 */
function read_cache(string $file): ?array {
    if (!is_file($file) || is_link($file)) return null;
    $j = json_decode((string)@file_get_contents($file), true);
    return (is_array($j) && isset($j['payload'], $j['fetchedAt']) && is_array($j['payload'])) ? $j : null;
}

/** bin/todo-board.py を実行して JSON を得る。失敗は ['error' => 理由]。 */
function build_board(string $root): array {
    $cmd = ['timeout', (string)BUILD_TIMEOUT, 'python3', $root . '/bin/todo-board.py', 'json'];
    $proc = @proc_open($cmd, [1 => ['pipe', 'w'], 2 => ['pipe', 'w']], $pipes, $root);
    if (!is_resource($proc)) return ['error' => 'データを作る処理を起動できませんでした'];
    $out = stream_get_contents($pipes[1]); fclose($pipes[1]);
    fclose($pipes[2]);
    $rc = proc_close($proc);
    $j = json_decode((string)$out, true);
    if (!is_array($j)) return ['error' => 'データを作る処理が応答しませんでした（終了コード ' . $rc . '）'];
    if (($j['ok'] ?? false) !== true) return ['error' => (string)($j['error'] ?? '取得に失敗しました')];
    return ['payload' => $j];
}

$cached = read_cache($CACHE);
$age    = $cached ? $now - (int)$cached['fetchedAt'] : PHP_INT_MAX;
$force  = isset($_GET['refresh']) && $age >= MIN_REFRESH;

if ($cached && $age < TTL && !$force) {
    echo json_encode($cached['payload'] + ['fetched_at' => (int)$cached['fetchedAt'], 'stale' => false], JSON_OPT);
    exit;
}

$r = build_board($ROOT);
if (isset($r['payload'])) {
    $dir = dirname($CACHE);
    if (!is_dir($dir)) @mkdir($dir, 0700, true);
    $tmp = $CACHE . '.tmp' . getmypid();
    if (@file_put_contents($tmp, json_encode(['fetchedAt' => $now, 'payload' => $r['payload']], JSON_OPT)) !== false) {
        @chmod($tmp, 0600);            // 顧客名・ToDo の題が入る
        @rename($tmp, $CACHE);
    }
    echo json_encode($r['payload'] + ['fetched_at' => $now, 'stale' => false], JSON_OPT);
    exit;
}

// ★取れなかったことを「0件」と言わない★
//   古い版があればそれを「古い」と明示して返す。無ければ ok:false＝画面は件数を出さずエラーを出す。
if ($cached) {
    echo json_encode($cached['payload'] + ['fetched_at' => (int)$cached['fetchedAt'], 'stale' => true,
                                           'stale_reason' => $r['error']], JSON_OPT);
    exit;
}
http_response_code(503);
echo json_encode(['ok' => false, 'error' => $r['error']], JSON_OPT);
