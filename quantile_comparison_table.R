## Quantile + reference + scenario comparison table helpers
##
## This file is intentionally standalone (no extra package deps).
## It provides a flexible function to:
## - compute quantiles for selected variables from a data.frame
## - optionally add reference values
## - optionally compare a scenario grid against the empirical distribution
##   (percentile via ECDF) and reference deltas
##
## Author: project helper script

`%||%` <- function(x, y) {
  if (is.null(x)) y else x
}

.format_prob_labels <- function(probs) {
  # Keep labels stable & readable (avoid scientific notation)
  # e.g. 0.05 -> "5%", 0.5 -> "50%"
  paste0(formatC(probs * 100, format = "fg", digits = 12), "%")
}

#' Build quantile and scenario comparison tables.
#'
#' @param data data.frame with numeric columns.
#' @param vars character vector of column names to analyze.
#' @param probs numeric vector of probabilities for quantiles.
#' @param reference_values named list or named numeric vector, e.g. list(AST=24.9, BW=61).
#' @param scenarios optional data.frame with the same variable columns; each row is a scenario.
#' @param scenario_names optional character vector to label each scenario row.
#' @param digits rounding digits applied to numeric outputs.
#' @param na.rm whether to remove NA when computing quantiles / ECDF.
#' @return list(quantiles=..., scenarios=..., metadata=...)
make_quantile_comparison_tables <- function(
  data,
  vars,
  probs = c(0.05, 0.25, 0.5, 0.75, 0.95),
  reference_values = NULL,
  scenarios = NULL,
  scenario_names = NULL,
  digits = 3,
  na.rm = TRUE
) {
  stopifnot(is.data.frame(data))
  stopifnot(is.character(vars) && length(vars) > 0)
  stopifnot(is.numeric(probs) && length(probs) > 0)

  missing_vars <- setdiff(vars, colnames(data))
  if (length(missing_vars) > 0) {
    stop("These vars are missing in `data`: ", paste(missing_vars, collapse = ", "))
  }

  # --- Quantiles ---
  q_mat <- sapply(vars, function(v) {
    x <- data[[v]]
    if (na.rm) x <- x[!is.na(x)]
    stats::quantile(x, probs = probs, na.rm = na.rm, names = FALSE)
  })
  q_df <- as.data.frame(q_mat, stringsAsFactors = FALSE)
  rownames(q_df) <- .format_prob_labels(probs)

  # Add reference row (optional)
  ref_row <- NULL
  if (!is.null(reference_values)) {
    if (is.list(reference_values)) {
      ref_vals <- vapply(vars, function(v) reference_values[[v]] %||% NA_real_, numeric(1))
    } else {
      # named numeric vector
      ref_vals <- vapply(vars, function(v) unname(reference_values[v] %||% NA_real_), numeric(1))
    }
    ref_row <- as.data.frame(as.list(ref_vals), stringsAsFactors = FALSE)
    names(ref_row) <- vars
    rownames(ref_row) <- "reference"
  }

  quantiles_out <- q_df
  if (!is.null(ref_row)) {
    quantiles_out <- rbind(quantiles_out, ref_row)
  }
  quantiles_out[vars] <- lapply(quantiles_out[vars], function(x) round(as.numeric(x), digits))

  # --- Scenario comparisons (optional) ---
  scenarios_out <- NULL
  if (!is.null(scenarios)) {
    stopifnot(is.data.frame(scenarios))
    missing_scenario_vars <- setdiff(vars, colnames(scenarios))
    if (length(missing_scenario_vars) > 0) {
      stop("These vars are missing in `scenarios`: ", paste(missing_scenario_vars, collapse = ", "))
    }

    n <- nrow(scenarios)
    if (!is.null(scenario_names)) {
      if (length(scenario_names) != n) {
        stop("`scenario_names` length must equal nrow(scenarios).")
      }
      scenario_id <- scenario_names
    } else {
      scenario_id <- paste0("S", seq_len(n))
    }

    # Build ECDFs per variable for percentile placement.
    ecdfs <- lapply(vars, function(v) {
      x <- data[[v]]
      if (na.rm) x <- x[!is.na(x)]
      stats::ecdf(x)
    })
    names(ecdfs) <- vars

    scenarios_out <- data.frame(scenario = scenario_id, stringsAsFactors = FALSE)
    for (v in vars) {
      val <- as.numeric(scenarios[[v]])
      scenarios_out[[v]] <- round(val, digits)

      # Percentile from ECDF, expressed as 0-100.
      pct <- ecdfs[[v]](val) * 100
      scenarios_out[[paste0(v, "_pct")]] <- round(as.numeric(pct), digits)

      if (!is.null(reference_values)) {
        ref_v <- if (is.list(reference_values)) {
          reference_values[[v]] %||% NA_real_
        } else {
          unname(reference_values[v] %||% NA_real_)
        }
        delta <- val - ref_v
        scenarios_out[[paste0(v, "_delta")]] <- round(as.numeric(delta), digits)

        pct_delta <- (val - ref_v) / ref_v * 100
        scenarios_out[[paste0(v, "_pct_delta")]] <- round(as.numeric(pct_delta), digits)
      }
    }
  }

  list(
    quantiles = quantiles_out,
    scenarios = scenarios_out,
    metadata = list(vars = vars, probs = probs, digits = digits, na.rm = na.rm)
  )
}

## ---------------------------
## Example (matches your snippet)
## ---------------------------
##
## probs <- c(0.05, 0.25, 0.5, 0.75, 0.95)
## reference_values <- list(Cavg_G3_P_AE = 0.80, AST = 24.9, BW = 61)
## comparison_scenarios <- data.frame(
##   Cavg_G3_P_AE = c(0.39,0.61,1.11,2.15,0.80,0.80,0.80,0.80,0.80,0.80,0.80,0.80),
##   AST          = c(24.9,24.9,24.9,24.9,15,19,35,57.54,24.9,24.9,24.9,24.9),
##   BW           = c(61,61,61,61,61,61,61,61,45.6,54,68,81.52),
##   stringsAsFactors = FALSE
## )
##
## res <- make_quantile_comparison_tables(
##   data = data_sf_toxin_processed,
##   vars = c("Cavg_G3_P_AE", "AST", "BW"),
##   probs = probs,
##   reference_values = reference_values,
##   scenarios = comparison_scenarios,
##   digits = 3
## )
##
## res$quantiles   # 5/25/50/75/95% + reference
## res$scenarios   # each scenario + percentile + deltas (vs reference)

