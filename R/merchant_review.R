# Rules are evaluated in row order. A rule may constrain description with a
# case-insensitive Perl regex and/or constrain the structured fields by equality.
# Blank selectors are wildcards. Supply exactly one merchant or merchant_field
# per rule. Use merchant_field = "institution" for an issuer rule.
apply_merchant_rules <- function(DT, rules) {
  required <- c("rule_id", "description_pattern", "account_type",
                "transaction_type", "merchant", "merchant_field")
  if (!data.table::is.data.table(DT) || !is.character(DT[["description"]])) {
    stop("DT must be a data.table with a character description column.")
  }
  if (!is.data.frame(rules) || !all(required %in% names(rules))) {
    stop("rules must contain: ", paste(required, collapse = ", "))
  }
  rules <- lapply(required, function(field) {
    values <- rules[[field]]
    if (!is.character(values)) {
      stop("Rule column must be character: ", field)
    }
    values[is.na(values)] <- ""
    values
  }) |> stats::setNames(required)

  if (any(!nzchar(trimws(rules$rule_id))) || anyDuplicated(rules$rule_id)) {
    stop("Rule IDs must be nonblank and unique.")
  }
  literal <- nzchar(trimws(rules$merchant))
  from_field <- nzchar(rules$merchant_field)
  if (any(literal == from_field) || any(!rules$merchant_field %in% c("", "institution"))) {
    stop("Each rule must supply a merchant or use institution as its merchant field.")
  }
  if (any(!(nzchar(rules$description_pattern) | nzchar(rules$account_type) |
             nzchar(rules$transaction_type)))) {
    stop("Each rule must have at least one selector.")
  }
  required_input <- c(
    if (any(nzchar(rules$account_type))) "account_type",
    if (any(nzchar(rules$transaction_type))) "transaction_type",
    if (any(from_field)) "institution"
  )
  for (field in required_input) {
    if (!is.character(DT[[field]])) {
      stop("DT must have a character ", field, " column for these rules.")
    }
  }

  n <- nrow(DT)
  merchant <- rule_id <- rep(NA_character_, n)
  status <- rep("Unresolved", n)
  description <- DT[["description"]]
  has_description <- !is.na(description) & nzchar(trimws(description))

  for (i in seq_along(rules$rule_id)) {
    eligible <- is.na(rule_id)
    pattern <- rules$description_pattern[i]
    if (nzchar(pattern)) {
      matches <- tryCatch(
        grepl(pattern, description, ignore.case = TRUE, perl = TRUE),
        warning = function(w) stop("Invalid description pattern in rule ", rules$rule_id[i]),
        error = function(e) stop("Invalid description pattern in rule ", rules$rule_id[i])
      )
      eligible <- eligible & has_description & matches
    }
    for (field in c("account_type", "transaction_type")) {
      if (nzchar(rules[[field]][i])) {
        eligible <- eligible & DT[[field]] %in% rules[[field]][i]
      }
    }
    if (from_field[i]) {
      values <- DT[[rules$merchant_field[i]]]
      matched <- which(eligible & !is.na(values) & nzchar(trimws(values)))
      merchant[matched] <- values[matched]
    } else {
      matched <- which(eligible)
      merchant[matched] <- rules$merchant[i]
    }
    rule_id[matched] <- rules$rule_id[i]
    status[matched] <- if (nzchar(pattern)) "Proposed" else "Assigned by rule"
  }

  review <- data.table::copy(DT)
  data.table::set(review, j = "proposed_merchant", value = merchant)
  data.table::set(review, j = "merchant_review_status", value = status)
  data.table::set(review, j = "merchant_rule_id", value = rule_id)
  review
}

# Calculate the queue from the review passed in by the caller.
unresolved <- function(review) {
  if (!is.data.frame(review) || !all(c("description", "merchant_review_status") %in% names(review))) {
    stop("review must contain description and merchant_review_status.")
  }
  pending <- data.table::as.data.table(review)[merchant_review_status %in% "Unresolved"]
  result <- pending[, list(transaction_count = .N), by = "description"]
  data.table::setorder(result, -transaction_count, description)
  result
}
