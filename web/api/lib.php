<?php
// Shared helpers for the Connectly "marketing API".

const TOKEN_PATTERN = '/^cx_[0-9a-f]{24}$/';   // any token of this form is valid (set at login)
const AGE_MIN = 20;                             // selectable ages; AGE_MAX means "AGE_MAX and older"
const AGE_MAX = 65;
const AGE_STEP = 5;                             // the Ads Manager offers 5-year steps (the API takes any age)

function config(): array
{
    static $cfg = null;
    return $cfg ??= require __DIR__ . '/config.php';
}

// The data file is ~220 kB; decoding it takes ~2 ms. With APCu it is decoded once.
function load_data(): array
{
    $file = __DIR__ . '/data/connectly.json';
    if (!is_file($file)) {
        fail(500, 'Data file missing on the server. Run R/07_make_web_data.R.');
    }
    $key = 'connectly:' . $file . ':' . filemtime($file);
    if (function_exists('apcu_fetch')) {
        $data = apcu_fetch($key, $ok);
        if ($ok) return $data;
    }
    $data = json_decode(file_get_contents($file), true);
    if (function_exists('apcu_store')) apcu_store($key, $data, 3600);
    return $data;
}

function send_json(array $payload, int $status = 200): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
}

function fail(int $status, string $message): void
{
    send_json(['error' => ['code' => $status, 'message' => $message]], $status);
    exit;
}

// Round to 2 significant digits, like the scraped dataset (R: signif(x, 2)).
function signif2(float $x): float
{
    if ($x <= 0) return 0;
    $f = 10 ** (floor(log10($x)) - 1);
    return round($x / $f) * $f;
}

function log_request(array $entry): void
{
    if (!config()['log_requests']) return;
    $dir = __DIR__ . '/logs';
    $entry = ['t' => date('c'), 'ip' => $_SERVER['REMOTE_ADDR'] ?? '-'] + $entry;
    @file_put_contents("$dir/requests.log", json_encode($entry, JSON_UNESCAPED_SLASHES) . "\n",
                       FILE_APPEND | LOCK_EX);
}
