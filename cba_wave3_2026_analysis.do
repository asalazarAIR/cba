/*
Author: Alejandra Salazar
Description: Exploritory analysis of the wave 3 WA CBA data.
*/

// Load data (bindquote is critical to avoid cells spilling over)
import delimited "wa_cba_wave_3_2026.csv", varnames(1) clear bindquote(strict)
count // 60,341

// Drop final response because it is empty 
drop final_response

// Drop verdict because it does not capture all T/F verdicts in the response variable
drop verdict

// Create an accurate final response variable. Steps are as follows:
	// (1) Extracting verdict (TRUE/FALSE/UNCLEAR) from response variable
	// (2) Extract count (numeric values) from response variable
	// Note: count overrides verdict because sometimes we have both
	// (3) Replace observations containing N/A, varies, unspecified, etc. as ""
	// (4) Rewrite numeric values with ranges
	// (5) Rewrite numeric values followed by text
	// (6) Resolve oddly written average for one observation
	// (7) Account for numbers that are not in "" after count
gen str100 final_response = ""
replace final_response = regexs(1) if regexm(response, `"verdict": "([^"]*)"') // 40k changes
replace final_response = regexs(1) if regexm(response, `"count": "([^"]*)"') // 12k changes
replace final_response = "" if ///
    regexm(lower(final_response), "^(n/?a|na|null|not specified|unlimited|unspecified)$") | ///
    regexm(lower(final_response), "varies") | regexm(lower(final_response), "per ") | ///
	regexm(lower(final_response), "^(any|any .*)$") // 10k changes 
replace final_response = string((real(regexs(1)) + real(regexs(2))) / 2) ///
    if regexm(final_response, "^([0-9.]+)-([0-9.]+)$") // 24 changes 
replace final_response = string(real(regexs(1))) if regexm(final_response, "^([0-9.]+)") // 33 changes 
replace final_response = "31" if final_response == "Average of 31/ no class above 35" // 1 change
replace final_response = regexs(1) if regexm(response, `"\"count\": ([0-9.]+)"' ) // 11k changes 
count if final_response == "" // 12k 

// Data checks
tab final_response, m
table final_response if !inlist(final_response,"TRUE","FALSE","UNCLEAR")

// Create indicator variables for unknown, false, and true
gen is_unknown = final_response == "UNCLEAR"
gen is_false = final_response == "FALSE"
gen is_true = final_response == "TRUE"

// Generate percentages by query
bysort query: egen pct_unknown = mean(is_unknown)
bysort query: egen pct_false = mean(is_false)
bysort query: egen pct_true = mean(is_true)

// Numeric summary statistics per query
destring final_response, gen(response_numeric) force
bysort query: egen mean_value = mean(response_numeric)
bysort query: egen min_value = min(response_numeric)
bysort query: egen max_value = max(response_numeric)

// Collapse to one row per query
collapse (mean) pct_unknown pct_false pct_true mean_value (min) min_value ///
         (max) max_value, by(query)

// Export
export excel using "D:/Project/Teacher Pipeline/RAND survey/WA CBA Survey/CBA Coding Analysis/cba_wave3_2026_analysis.xls", firstrow(variables) replace

stop 
/**************Need updated query list (I think)********************/
// Changes for consistency between variable naming 
gen str200 QueryStatement = substr(query, 1, 200)
drop query

// Merge in original query list to preserve the correct order
merge 1:m QueryStatement using "D:\Project\Teacher Pipeline\RAND survey\WA CBA Survey\CBA Coding Analysis\Query_List_3-6-26.dta"
	//     Result                      Number of obs
	//     -----------------------------------------
	//     Not matched                           227
	//         from master                       114  (_merge==1)
	//         from using                        113  (_merge==2)
	//
	//     Matched                               123  (_merge==3)
	//     -----------------------------------------
sort queryorder