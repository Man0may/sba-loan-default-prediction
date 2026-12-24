# Manomay Bhavani and Adithya Menon
# Predicting default on SBA 7(a) loans
# Part 1: data cleaning
#
# Input:  data/FOIA_7a_FY2010_FY2019_asof_260930.csv (download link in the README)
# Output: data/sba_clean.RData (20,000-loan sample, split into training, validation and test sets)
#
# Run from the main project folder: Rscript R/01_clean_data.R

raw_file <- "data/FOIA_7a_FY2010_FY2019_asof_260930.csv"
if (!file.exists(raw_file)) stop("Put the SBA file here first: ", raw_file)

sba <- read.csv(raw_file, na.strings = "")
nrow(sba)
table(sba$LoanStatus, useNA = "ifany")

# 1. Keep loans that were paid in full or charged off, and create the outcome variable
sba <- sba[sba$LoanStatus %in% c("P I F", "CHGOFF"), ]
sba$default <- ifelse(sba$LoanStatus == "CHGOFF", 1, 0)
nrow(sba)

# 2. Remove loans with a term or interest rate of 0 (not possible for a real loan)
sba <- sba[sba$TermInMonths > 0 & sba$InitialInterestRate > 0, ]
nrow(sba)

# 3. Keep loans whose full term ended by fiscal year 2026 (the data is as of the end of FY2026),
#    so every loan had its full term to be paid in full or charged off
sba$term_years <- sba$TermInMonths / 12
sba <- sba[sba$ApprovalFY + sba$term_years <= 2026, ]
nrow(sba)

# 4. Explanatory variables
sba$log_loan        <- log(sba$GrossApproval)
sba$guarantee_share <- sba$SBAGuaranteedApproval / sba$GrossApproval
sba$interest_rate   <- sba$InitialInterestRate
sba$variable_rate   <- ifelse(sba$FixedorVariableInterestInd == "V", 1, 0)
sba$revolver        <- ifelse(sba$RevolverStatus == "Y", 1, 0)
sba$collateral      <- ifelse(sba$CollateralInd == "Y", 1, 0)
sba$franchise       <- ifelse(is.na(sba$FranchiseCode), 0, 1)
sba$log_jobs        <- log(sba$JobsSupported + 1)
sba$business_type   <- sba$BusinessType
sba$approval_fy     <- sba$ApprovalFY

# Business age (the categories changed in FY2018, so they are combined into 4 groups)
sba$business_age <- "Existing"
sba$business_age[sba$BusinessAge == "Startup, Loan Funds will Open Business"] <- "Startup"
sba$business_age[sba$BusinessAge == "New, Less than 1 Year old"] <- "New"
sba$business_age[sba$BusinessAge == "New Business or 2 years or less"] <- "New"
sba$business_age[sba$BusinessAge == "Unanswered"] <- "Unknown"
sba$business_age[is.na(sba$BusinessAge)] <- "Unknown"

# Industry sector: first 2 digits of the 6-digit NAICS code.
# Sectors with very few loans are combined into one group (99 = other)
sba$sector <- floor(sba$NaicsCode / 10000)
sba$sector[sba$sector %in% c(21, 22, 49, 55, 92)] <- 99

# Processing method: the main methods are kept, the rest are combined into "Other"
sba$method <- "Other"
sba$method[sba$ProcessingMethod == "SBA Express Program"]             <- "SBA Express"
sba$method[sba$ProcessingMethod == "Preferred Lenders Program"]       <- "Preferred Lenders"
sba$method[sba$ProcessingMethod == "7a General"]                      <- "7a General"
sba$method[sba$ProcessingMethod == "Small Loan Advantage Initiative"] <- "Small Loan Advantage"
sba$method[sba$ProcessingMethod == "Patriot Express Loans"]           <- "Patriot Express"
sba$method[sba$ProcessingMethod == "Community Express"]               <- "Community Express"

# Lender type: FDIC number = bank, NCUA number = credit union, neither = non-bank lender
sba$lender_type <- ifelse(!is.na(sba$BankFDICNumber), "Bank",
                          ifelse(!is.na(sba$BankNCUANumber), "Credit union", "Non-bank"))

# Lender is in the same state as the business
sba$same_state <- ifelse(sba$BankState == sba$ProjectState, 1, 0)

# Census region of the business (U.S. territories stay NA)
northeast <- c("CT", "ME", "MA", "NH", "RI", "VT", "NJ", "NY", "PA")
midwest   <- c("IL", "IN", "MI", "OH", "WI", "IA", "KS", "MN", "MO", "NE", "ND", "SD")
south     <- c("DE", "DC", "FL", "GA", "MD", "NC", "SC", "VA", "WV", "AL", "KY", "MS",
               "TN", "AR", "LA", "OK", "TX")
west      <- c("AZ", "CO", "ID", "MT", "NV", "NM", "UT", "WY", "AK", "CA", "HI", "OR", "WA")
sba$region <- NA
sba$region[sba$ProjectState %in% northeast] <- "Northeast"
sba$region[sba$ProjectState %in% midwest]   <- "Midwest"
sba$region[sba$ProjectState %in% south]     <- "South"
sba$region[sba$ProjectState %in% west]      <- "West"

# 5. Keep only the outcome and the explanatory variables. This drops borrower and lender
#    names and addresses, and variables that show the outcome (paid-in-full date,
#    charge-off date and amount)
sba <- sba[c("default", "log_loan", "guarantee_share", "interest_rate", "variable_rate",
             "term_years", "revolver", "collateral", "franchise", "log_jobs",
             "business_type", "business_age", "sector", "method", "lender_type",
             "same_state", "region", "approval_fy")]
sba <- sba[complete.cases(sba), ]
nrow(sba)

for (v in c("business_type", "business_age", "sector", "method",
            "lender_type", "region", "approval_fy")) {
  sba[[v]] <- as.factor(sba[[v]])
}

# 6. Random sample of 20,000 loans, then 70% training and 30% test
set.seed(1)
sba <- sba[sample(1:nrow(sba), 20000), ]
set.seed(1)
new   <- sample(c(TRUE, FALSE), nrow(sba), replace = TRUE, prob = c(0.7, 0.3))
train <- sba[new, ]
test  <- sba[!new, ]

# 7. Hold out 25% of the training set for validation. The threshold and the number of
#    neighbors are chosen here, so the test set is only used for the final results
set.seed(2)
in_fit <- sample(c(TRUE, FALSE), nrow(train), replace = TRUE, prob = c(0.75, 0.25))
fit    <- train[in_fit, ]
valid  <- train[!in_fit, ]

c(sample = nrow(sba), train = nrow(train), fit = nrow(fit), valid = nrow(valid), test = nrow(test))
c(train = mean(train$default), valid = mean(valid$default), test = mean(test$default))

save(sba, train, fit, valid, test, file = "data/sba_clean.RData")
