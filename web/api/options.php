<?php
// GET api/options.php -> everything the Ads Manager can target (no user counts).
require __DIR__ . '/lib.php';

$data = load_data();

$regions = array_values(array_unique(array_column($data['countries'], 'region')));
sort($regions);

send_json([
    'objectives' => [
        ['id' => 'awareness',  'label' => 'Awareness',  'result' => 'ad views',
         'description' => 'Show your ad to as many people as possible.'],
        ['id' => 'traffic',    'label' => 'Traffic',    'result' => 'website visits',
         'description' => 'Send people to your website.'],
        ['id' => 'engagement', 'label' => 'Engagement', 'result' => 'likes & comments',
         'description' => 'Get more likes, comments and shares (and the occasional "Who is this?").'],
        ['id' => 'leads',      'label' => 'Leads',      'result' => 'sign-ups',
         'description' => 'Collect phone numbers. Landlines welcome.'],
        ['id' => 'sales',      'label' => 'Sales',      'result' => 'conversions',
         'description' => 'Find people likely to buy your product.'],
    ],
    'countries' => $data['countries'],
    'regions' => $regions,
    'genders' => ['female', 'male'],
    'age' => config()['age_targeting']
        ? ['min' => AGE_MIN, 'max' => AGE_MAX, 'step' => AGE_STEP, 'max_is_open' => true] : null,
    'interests' => $data['interests'],
]);
