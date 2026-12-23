source("R/merchant_review.R")

DT <- data.table::data.table(
  description = c("SQ *EXAMPLE CAFE SEATTLE WA", "EXAMPLE CAFE PORTLAND OR",
                  "PAYMENT - THANK YOU", "INTEREST CHARGED", "PAYMENT - THANK YOU",
                  "PAYMENT - THANK YOU", "", NA, "UNKNOWN", "UNKNOWN"),
  account_type = c(rep("credit_card", 4), "checking", rep("credit_card", 5)),
  transaction_type = c("purchase", "purchase", "payment", "interest",
                       "payment", "payment", rep("purchase", 4)),
  institution = c(rep("Example Bank", 5), NA, rep("Example Bank", 4)),
  amount = seq_len(10)
)
rules <- data.table::data.table(
  rule_id = c("CAFE", "PAYMENT_ISSUER", "INTEREST_ISSUER", "OTHER_CAFE"),
  description_pattern = c("^(?:SQ \\*)?EXAMPLE CAFE\\b", "", "", "EXAMPLE CAFE"),
  account_type = c("", "credit_card", "credit_card", ""),
  transaction_type = c("", "payment", "interest", ""),
  merchant = c("Example Cafe", "", "", "Second candidate"),
  merchant_field = c("", "institution", "institution", "")
)
original <- data.table::copy(DT)
original_rules <- data.table::copy(rules)
review <- apply_merchant_rules(DT, rules)
stopifnot(
  data.table::is.data.table(review),
  identical(DT, original),
  identical(rules, original_rules),
  identical(review[, names(DT), with = FALSE], DT),
  identical(review$proposed_merchant, c("Example Cafe", "Example Cafe", "Example Bank",
                                      "Example Bank", rep(NA_character_, 6))),
  identical(review$merchant_rule_id[1:4], c("CAFE", "CAFE", "PAYMENT_ISSUER", "INTEREST_ISSUER")),
  identical(review$merchant_review_status[1:4],
            c("Proposed", "Proposed", "Assigned by rule", "Assigned by rule")),
  identical(apply_merchant_rules(review, rules), review),
  identical(unresolved(review)[description %in% "UNKNOWN"]$transaction_count, 2L),
  nrow(unresolved(review[1:4])) == 0L,
  nrow(apply_merchant_rules(DT[0], rules)) == 0L,
  all(apply_merchant_rules(DT, rules[0])$merchant_review_status == "Unresolved")
)
invalid <- data.table::copy(rules)
invalid$description_pattern[1] <- "["
stopifnot(inherits(try(apply_merchant_rules(DT, invalid), silent = TRUE), "try-error"))
cat("Merchant review: synthetic checks passed.\n")
