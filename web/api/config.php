<?php
// Connectly API settings. Re-create the data files with R/07_make_web_data.R.
return [
    'variant'       => 'medium',   // easy | medium | hard  -> data/connectly_<variant>.json
    'age_targeting' => true,       // false: hide the age selector (18-65+), ignore age_min/age_max
    'log_requests'  => true,       // append one line per request to logs/requests.log
];
