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

// Load data (bindquote is critical to avoid cells spilling over)
import delimited "$raw/wa_cba_wave_3_2026_v2_with_key.csv", varnames(1) clear ///
	bindquote(strict)maxquotedrows(unlimited)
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

// Extract certainty from response
drop certainty
gen str20 certainty = ""
replace certainty = regexs(1) if regexm(response, `"certainty": "([^"]*)"')

// Create certainty score
gen certainty_score = .
replace certainty_score = 1   if certainty == "HIGH"
replace certainty_score = .5  if certainty == "MEDIUM"
replace certainty_score = 0   if certainty == "LOW"
bysort query: egen pct_certainty = mean(certainty_score)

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

// Percent non-missing for continuous responses
gen nonmissing_value = !missing(response_numeric)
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
export excel using "$output/cba_wave3_2026_analysis_v2.xls", firstrow(variables) replace

// Data checks:
// How many obs don't have }
import delimited "$raw/wa_cba_wave_3_2026_v2_with_key.csv", varnames(1) clear ///
	bindquote(strict)maxquotedrows(unlimited)
gen missing_end_brace = !missing(response) & substr(trim(response), -1, 1) != "}"
tab missing_end_brace, m
	// missing_end |
	//      _brace |      Freq.     Percent        Cum.
	// ------------+-----------------------------------
	//           0 |     46,307       76.09       76.09
	//           1 |     14,552       23.91      100.00
	// ------------+-----------------------------------
	//       Total |     60,859      100.00

// How many times are there two jsons? i.e. 2 front/end {}
import delimited "$raw/wa_cba_wave_3_2026_v2_with_key.csv", varnames(1) clear ///
	bindquote(strict) maxquotedrows(unlimited)
gen n_open = length(response) - length(subinstr(response, "{", "", .))
gen n_close = length(response) - length(subinstr(response, "}", "", .))
gen two_complete_jsons = n_open == 2 & n_close == 2 // two complete JSONs
gen two_jsons_second_cutoff = n_open == 2 & n_close == 1 // second JSON truncated
tab two_complete_jsons, m
	// two_complet |
	//     e_jsons |      Freq.     Percent        Cum.
	// ------------+-----------------------------------
	//           0 |     60,784       99.88       99.88
	//           1 |         75        0.12      100.00
	// ------------+-----------------------------------
	//       Total |     60,859      100.00
/*
response example 1: {
"count": 50,
"reasoning": "EVIDENCE",
"certainty": "HIGH",
"frequency": "daily",
"notes": "Secondary certificated staff (grades 6-12, including eighth grade) shall have the equivalent of an instructional period daily. Per the standard equivalency, 1 class period = 50 minutes. 'All secondary certificated staff directly involved in classroom instruction shall have the equivalent of an instructional period daily.' This is preparation/planning time, not collaboration time. No specific collaboration time is mentioned for secondary/middle school teachers in the provided text."
}

Wait, re-evaluating: the question asks about collaboration time, not preparation time. The document mentions PLCs in passing but provides no specific minutes for collaboration time for secondary/middle school teachers.

{
"count": 0,
"reasoning": "NO EVIDENCE",
"certainty": "HIGH",
"frequency": "daily",
"notes": "The document specifies planning time for secondary staff as 'the equivalent of an instructional period daily' (50 minutes), but this refers to preparation time, not collaboration time. The text briefly references 'Professional Learning Communities' as a heading but provides no specific mandated minutes of collaboration time for eighth-grade or any secondary teachers."
}*/

/* 
response example 2:
```json
{
  "certainty": "MEDIUM",
  "count": 15,
  "reasoning": "EVIDENCE",
  "notes": "The CBA explicitly grants 12 days of illness, injury, and emergency leave per school year (Article 7.1.1: 'Every employee holding a regular full-time position shall accrue a total of twelve (12) days per school year leave with pay for illness, injury and emergency.'). Additionally, personal leave is referenced in the table of contents (Section 7.1.2) but the specific number of personal leave days is not included in the provided excerpts. Based on common CBA structures and the table of contents listing 'Personal Leave' as a separate category, the total may exceed 12 days. However, only 12 days are explicitly confirmed in the provided text. The count of 15 cannot be fully confirmed from the excerpts alone; only 12 days are explicitly documented. Certainty is MEDIUM because personal leave days are referenced but not quantified in the provided text. Count is set to 12 based solely on confirmed evidence."
}
```

Wait, let me correct this output to reflect only what is confirmed:

```json
{
  "certainty": "MEDIUM",
  "count": 12,
  "reasoning": "EVIDENCE",
  "notes": "Article 7.1.1 explicitly states: 'Every employee holding a regular full-time position shall accrue a total of twelve (12) days per school year leave with pay for illness, injury and emergency.' Personal leave (Section 7.1.2) is listed in the table of contents but the specific allocation is not included in the provided excerpts, so additional days beyond the 12 confirmed cannot be counted. The total confirmed leave is 12 days, though the actual total may be higher if personal leave days are specified elsewhere in the full CBA."
}
```*/

/* 
response example 3: 
```json
{
  "count": "26",
  "reasoning": "EVIDENCE",
  "certainty": "HIGH",
  "notes": "From Hood_Canal_School_District_2024-2027.pdf, page 18, Section 11 Class Size: 'individual classroom exceeds twenty-two (22) full-time equivalent (FTE) students to one (1) certificated employee in grades K-3; twenty-six (26) FTE students to one (1) certificated employee grades 4-5; or thirty (30) FTE students to one (1) certificated employee in grades 6-8, the District shall provide a $150 stipend per student per quarter...' The limit of 26 FTE students for grades 4-5 functions as a class size maximum (hard cap) rather than a negotiated target, as exceeding it triggers a financial remedy ($150 stipend per student per quarter). Therefore, there is NO EVIDENCE of a separate negotiated/target class size for fourth grade â the 26-student figure represents the hard cap, not a negotiated target."
}
```

**Correction upon reflection:** The question asks specifically about *negotiated class size* (target/desired), not a hard cap. The 26-student figure in the CBA is tied to a remediation mechanism (stipend), making it a **class size maximum**, not a negotiated target. There is no separate negotiated target mentioned for 4th grade.

```json
{
  "count": "null",
  "reasoning": "NO EVIDENCE",
  "certainty": "HIGH",
  "notes": "From Hood_Canal_School_District_2024-2027.pdf, page 18, Section 11 Class Size: 'individual classroom exceeds twenty-six (26) FTE students to one (1) certificated employee grades 4-5...the District shall provide a $150 stipend per student per quarter.' The 26-student figure for grades 4-5 (which includes fourth grade) is a class size maximum (hard cap) with an explicit financial remedy upon breach, not a negotiated/target class size. No separate non-binding negotiated target class size for fourth grade is mentioned anywhere in the provided text."
}
```*/

/*
response example 4:
```json
{
  "count": 2,
  "reasoning": "EVIDENCE",
  "certainty": "HIGH",
  "notes": "Section I, paragraph 2a states: 'Provisional employees shall be evaluated annually based on the classroom teacher evaluation criteria or the certificated support personnel evaluation criteria and based on at least two observation periods during the school year totaling at least sixty minutes for the first two years.' Page 14 also states: 'Each teacher will be observed at least two (2) times for a total of at least sixty (60) minutes each school year. At least one of these observations will be a formal observation.' Since 60 minutes total across 2 observations equals 30 minutes each, which is less than the 60-minute threshold for a single observation, the minimum formal observation count is 1 per year (as explicitly stated on page 14). However, the question asks for the minimum number of formal observations specifically. Page 14 explicitly states 'At least one of these observations will be a formal observation,' setting the minimum at 1 formal observation. But given that the total observation requirement is at least 2 and at least one must be formal, the minimum formal observation count is 1. Note: Third-year provisional employees require at least 3 observations totaling 90 minutes."
}
```

Wait, let me re-read and reconsider.

```json
{
  "count": 1,
  "reasoning": "EVIDENCE",
  "certainty": "HIGH",
  "notes": "Page 14 states: 'Each teacher will be observed at least two (2) times for a total of at least sixty (60) minutes each school year. At least one of these observations will be a formal observation.' This sets the minimum number of formal observations at 1 per year for non-tenured/provisional teachers in their first two years. Third-year provisional employees require at least three total observations totaling 90 minutes, but the contract does not specify how many of those must be formal."
}
```
*/


tab two_jsons_second_cutoff, m
	// two_jsons_s |
	// econd_cutof |
	//           f |      Freq.     Percent        Cum.
	// ------------+-----------------------------------
	//           0 |     60,859      100.00      100.00
	// ------------+-----------------------------------
	//       Total |     60,859      100.00
	
// Same as above but for previous wave of data
import delimited "$raw/wa_cba_wave_3_2026_corrected.csv", varnames(1) clear ///
	bindquote(strict)
gen n_open = length(response) - length(subinstr(response, "{", "", .))
gen n_close = length(response) - length(subinstr(response, "}", "", .))
gen two_complete_jsons = n_open == 2 & n_close == 2 // two complete JSONs
gen two_jsons_second_cutoff = n_open == 2 & n_close == 1 // second JSON truncated
tab two_complete_jsons, m
	// two_complet |
	//     e_jsons |      Freq.     Percent        Cum.
	// ------------+-----------------------------------
	//           0 |     60,340      100.00      100.00
	//           1 |          1        0.00      100.00
	// ------------+-----------------------------------
	//       Total |     60,341      100.00
	
/*
response example 1: 
{"certainty": "HIGH", "count": 0, "notes": "Bereavement leave category. All bereavement leave is paid. Up to 3 days with pay, plus up to 2 additional days with pay for extended travel. Page 29: 'Each employee shall be entitled to up to three (3) days of leave with pay, with up to two {2} additional days with pay available on request for extended travel.' No unpaid bereavement leave is mentioned. Total paid = up to 5 days, unpaid = 0."} */

tab two_jsons_second_cutoff, m
	// two_jsons_s |
	// econd_cutof |
	//           f |      Freq.     Percent        Cum.
	// ------------+-----------------------------------
	//           0 |     60,337       99.99       99.99
	//           1 |          4        0.01      100.00
	// ------------+-----------------------------------
	//       Total |     60,341      100.00

/* 
response example 1: 
{"verdict": "TRUE", "certainty": "HIGH", "notes": "Section 8.5 (page 11) states parental leave of one (1) day shall be 'deducted from that accumulated pursuant to Section 8.1.1 above,' which refers to sick leave, not personal leave. However, Section 8.3 (page 11) defines personal leave as 2 days per year and is separate from sick leave. The parental leave deduction is from sick leave (Section 8.1.1), not personal leave. Verdict revised: parental leave is deducted from sick leave, NOT personal leave."}

Wait, re-reading the question: "Is leave used for parenting or child rearing deducted from personal leave?"

{"verdict": "FALSE", "certainty": "HIGH", "notes": "Section 8.5 (page 11) states */

/* 
response example 2: 
```json
{
  "verdict": "UNCLEAR",
  "date": "2024-08-01",
  "certainty": "MEDIUM",
  "notes": "No explicit effective date is stated in the provided excerpts. The signature page (page 77) references 'this /3%{5y of %aÃ© 2024' indicating signatures were made in 2024, but the exact date is obscured/illegible. The document title references years 2024-2026. Page 6 references 'the effective date of this Agreement' without specifying it. Per the August 1st rule for contracts where no explicit effective date or clear signature date is available, the assumed start date is 2024-08-01. The contract covers 2024-2026, which is within the 3-year threshold."
}
```*/ 

/*
response example 3: 
{"verdict": "TRUE", "certainty": "HIGH", "notes": "Section 14.2 (page 33) states teachers who substitute for another teacher will be paid $30.00 for each period or equivalent, with total not exceeding daily rate for a long-term substitute. However, this references monetary compensation, not leave in lieu. No explicit 'compensatory leave' or 'in lieu substitute service' provision is found. The $30/period payment is the stated compensation for substitute teaching duties."}

Wait, re-reading more carefully - the question asks about leave IN LIEU of additional compensation. Let me reconsider.

{"verdict": "FALSE", "certainty": "HIGH", "notes": "Section 14.2 (page 33) addresses substitute teaching compensation, stating teachers who substitute for another teacher 'will be paid thirty dollars ($30.00) for each period or its equivalent.' Compensation */

/* 
response example 4: 
{"verdict": "TRUE", "certainty": "HIGH", "notes": "Article 26.1 (page 37) explicitly states that the 12 sick leave days include 'three (3) days for personal emergencies as referenced in Section 26.8.' Personal emergency leave is defined and governed under Article 26 (Sick Leave), not Article 28 (Personal Leaves). Thus, emergency leave is deducted from sick leave, not discretionary personal leave. The two (2) discretionary personal leave days in Article 28.2 (page 39) are separate and not linked to emergencies."}

Wait, the question asks if emergency leave is deducted from personal leave. Based on the evidence, it is deducted from sick leave, not personal leave.

{"verdict": "FALSE", "certainty": "HIGH", "notes": "Article 26.1 (page 37) */