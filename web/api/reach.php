<?php
// POST api/reach.php -> estimated reachable audience (monthly active users) for a targeting spec.
//
// Request (JSON body):
// {
//   "access_token": "cx_0123456789abcdef01234567",
//   "objective": "traffic",
//   "targeting": {
//     "countries": ["DEU", "FRA"],     // ISO3 codes, at least one
//     "genders":   ["female"],         // [] or omitted = all
//     "age_min": 20, "age_max": 65,    // 20-65, age_max 65 = "65+" (as on Facebook)
//     "interests": ["cars", "golf"]    // [] or omitted = no interest filter; several = OR
//   }
// }
// Response: {"estimate_ready": true, "estimate_mau": 1200000, "below_minimum": false, ...}
require __DIR__ . '/lib.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    header('Allow: POST');
    fail(405, 'Use POST with a JSON body.');
}

$req = json_decode(file_get_contents('php://input'), true);
if (!is_array($req)) fail(400, 'Request body must be valid JSON.');

$token = $req['access_token'] ?? '';
if (!is_string($token) || !preg_match(TOKEN_PATTERN, $token)) {
    fail(401, 'Invalid or missing access_token. Please log in to Connectly first.');
}

$data = load_data();
$t = $req['targeting'] ?? null;
if (!is_array($t)) fail(400, 'Missing "targeting" object.');

$objective = $req['objective'] ?? 'awareness';
if (!in_array($objective, ['awareness', 'traffic', 'engagement', 'leads', 'sales'], true)) {
    fail(400, "Unknown objective \"$objective\".");
}

// countries
$countries = $t['countries'] ?? [];
if (!is_array($countries) || count($countries) === 0) {
    fail(400, 'targeting.countries must be a non-empty list of ISO3 codes.');
}
$countries = array_values(array_unique(array_map(fn($c) => strtoupper((string)$c), $countries)));
foreach ($countries as $c) {
    if (!isset($data['cells'][$c])) fail(400, "Unknown country code \"$c\".");
}

// genders
$genders = $t['genders'] ?? [];
if ($genders === 'all') $genders = [];
if (!is_array($genders)) fail(400, 'targeting.genders must be a list.');
$genders = array_values(array_unique($genders));
foreach ($genders as $g) {
    if (!in_array($g, ['female', 'male'], true)) fail(400, "Unknown gender \"$g\" (use \"female\" or \"male\").");
}
if (count($genders) === 0) $genders = ['female', 'male'];

// age: like Facebook, age_max = 65 means "65+". Users are stored in the 5-year bands of the
// data file (the last one open); within a band they are spread evenly over the years.
$bands = $data['age_bands'];
$age_min = AGE_MIN;
$age_max = AGE_MAX;
$band_frac = array_fill(0, count($bands), 1.0);   // share of each band inside the selected range
if (config()['age_targeting']) {
    $age_min = filter_var($t['age_min'] ?? AGE_MIN, FILTER_VALIDATE_INT);
    $age_max = filter_var($t['age_max'] ?? AGE_MAX, FILTER_VALIDATE_INT);
    if ($age_min === false || $age_max === false || $age_min < AGE_MIN || $age_max > AGE_MAX || $age_min > $age_max) {
        fail(400, 'age_min and age_max must be whole numbers from ' . AGE_MIN . ' to ' . AGE_MAX
                  . ' (age_max ' . AGE_MAX . ' = ' . AGE_MAX . '+), age_min <= age_max.');
    }
    $upper = $age_max === AGE_MAX ? PHP_INT_MAX : $age_max;
    foreach ($bands as $k => $b) {
        if ($b['max'] === null) {            // open band: inside the range only with "65+"
            $band_frac[$k] = ($upper === PHP_INT_MAX && $age_min <= $b['min']) ? 1.0 : 0.0;
            continue;
        }
        $years = max(0, min($b['max'], $upper) - max($b['min'], $age_min) + 1);
        $band_frac[$k] = $years / ($b['max'] - $b['min'] + 1);
    }
}

// interests
$interests = $t['interests'] ?? [];
if (!is_array($interests)) fail(400, 'targeting.interests must be a list.');
$interests = array_values(array_unique($interests));
$known = array_column($data['interests'], 'id');
foreach ($interests as $i) {
    if (!in_array($i, $known, true)) fail(400, "Unknown interest \"$i\".");
}

// sum over country x gender cells
$total = 0.0;
foreach ($countries as $c) {
    foreach ($genders as $g) {
        $cell = $data['cells'][$c][$g] ?? null;
        if ($cell === null) continue;
        $users = 0.0;
        foreach ($band_frac as $b => $f) $users += $f * $cell['age'][$b];
        $int_share = 1.0;
        if ($interests) {
            $none = 1.0;
            foreach ($interests as $i) $none *= 1 - $cell['int'][$i];
            $int_share = 1 - $none;
        }
        $total += $users * $int_share;
    }
}

$floor = $data['floor'];
$below = $total < $floor;
$estimate = $below ? $floor : signif2($total);

log_request(['n_countries' => count($countries), 'genders' => $genders,
             'age' => [$age_min, $age_max], 'interests' => $interests, 'mau' => $estimate]);

send_json([
    'estimate_ready' => true,
    'estimate_mau' => (int)$estimate,
    'below_minimum' => $below,          // true: the real number is smaller, shown as "< 1,000"
    'objective' => $objective,
    'targeting' => [
        'countries' => $countries,
        'genders' => $genders,
        'age_min' => $age_min,
        'age_max' => $age_max,
        'interests' => $interests,
    ],
]);
