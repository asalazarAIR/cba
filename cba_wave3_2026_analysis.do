/*
Author: Alejandra Salazar
Description: Exploritory analysis of the wave 3 WA CBA data.
*/

cd "D:/Project/Teacher Pipeline/RAND survey/WA CBA Survey"

global raw "Raw data"
global output "Output"
global cleaned "Cleaned data"

/*******************************************************************************
Step 1: Create summary statistics of raw wave 3 data by queries.
*******************************************************************************/

// Load data 
//ssc install pq
pq use "$raw/wa_cba_wave_3_2026_with_key.parquet", clear 
count // 57,233

// Create certainty score
gen certainty_score = .
replace certainty_score = 1   if certainty == "HIGH"
replace certainty_score = .5  if certainty == "MEDIUM"
replace certainty_score = 0   if certainty == "LOW"
bysort query: egen pct_certainty = mean(certainty_score)

// Create indicator variables for unknown, false, and true 
gen is_unknown = verdict == "UNCLEAR"
gen is_false = verdict == "FALSE"
gen is_true = verdict == "TRUE"

// Generate percentages for known, unknown, and true by query
bysort query: egen pct_unknown = mean(is_unknown)
bysort query: egen pct_false = mean(is_false)
bysort query: egen pct_true = mean(is_true)

// Use the first number only for numeric values such as 1.50-3.00 or 10 (K-5) / 3 (6-12, per period) 
gen count_numeric = real(regexs(1)) if regexm(count, "^([0-9.]+)")

// Numeric summary statistics per query
bysort query: egen mean_value = mean(count_numeric)
bysort query: egen min_value = min(count_numeric)
bysort query: egen max_value = max(count_numeric)

// Percent non-missing for continuous responses
gen nonmissing_value = !missing(count_numeric)
bysort query: egen pct_nonmissing_value = mean(nonmissing_value)

// Collapse to one row per query
collapse (mean) pct_unknown pct_false pct_true pct_certainty ///
         pct_nonmissing_value mean_value (min) min_value (max) max_value, ///
         by(query_key query)

// Changes for consistency between variable naming 
gen str200 QueryStatement = substr(query, 1, 200)
drop query
	
// Sort and order variables 
sort query_key
order query_key QueryStatement pct_unknown pct_false pct_true pct_certainty ///
	pct_nonmissing_value mean_value min_value max_value

// Export
export excel using "cba/cba_wave3_analysis_8.31.2026.xls", firstrow(variables) replace
