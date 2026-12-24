# Manomay Bhavani and Adithya Menon
# Predicting default on SBA 7(a) loans
# Part 2: models
#
# Input:  data/sba_clean.RData (made by R/01_clean_data.R)
# Output: results/*.csv and figures/*.png
#
# How the sets are used:
#   1. Models are fit on `fit`, and the threshold and k are chosen on `valid`
#   2. Models are refit on all of `train` (fit + valid)
#   3. Results are measured once on `test`

library(pROC)
library(glmnet)
library(class)
library(randomForest)
library(gbm)

load("data/sba_clean.RData")

# Accuracy, recall, precision and F-score at a threshold
metrics <- function(phat, y, thr) {
  cls <- ifelse(phat >= thr, 1, 0)
  TP <- sum(cls == 1 & y == 1)
  TN <- sum(cls == 0 & y == 0)
  FP <- sum(cls == 1 & y == 0)
  FN <- sum(cls == 0 & y == 1)
  recall <- TP / (TP + FN)
  prec   <- ifelse(TP + FP == 0, 0, TP / (TP + FP))
  Fs     <- ifelse(prec + recall == 0, 0, 2 * prec * recall / (prec + recall))
  c(Accuracy = (TP + TN) / length(y), Recall = recall, Precision = prec, F_score = Fs)
}
get_auc <- function(y, phat) as.numeric(auc(roc(y, phat, quiet = TRUE)))

# x variables as a matrix with dummy variables (for lasso and KNN)
make_x <- function(d) model.matrix(default ~ ., d)[, -1]

# KNN on standardized variables (mean and sd come from the first set only)
run_knn <- function(from, to, k) {
  x1 <- scale(make_x(from))
  x1[is.nan(x1)] <- 0
  sds <- attr(x1, "scaled:scale")
  sds[sds == 0] <- 1
  x2 <- scale(make_x(to), center = attr(x1, "scaled:center"), scale = sds)
  set.seed(1)
  as.numeric(as.character(knn(x1, x2, as.factor(from$default), k = k)))
}

# ---- 1. Choose the threshold and k on the validation set ----

logit_fit <- glm(default ~ ., family = binomial, data = fit)
p_valid   <- predict(logit_fit, valid, type = "response")
thr_grid  <- (1:19) / 20
thr_table <- data.frame(threshold = thr_grid,
                        t(sapply(thr_grid, function(t) metrics(p_valid, valid$default, t))))
best_thresh <- thr_table$threshold[which.max(thr_table$F_score)]
print(thr_table)
best_thresh

k_grid <- (1:15) * 2 - 1
F_k    <- sapply(k_grid, function(k) metrics(run_knn(fit, valid, k), valid$default, 0.5)["F_score"])
best_k <- k_grid[which.max(F_k)]
best_k

# ---- 2. Refit on the full training set and predict the test set ----

y_ts <- test$default
pred <- list()

logit <- glm(default ~ ., family = binomial, data = train)
pred[["Logit"]] <- predict(logit, test, type = "response")

# Backward selection with BIC
logit_bwd <- step(logit, direction = "backward", k = log(nrow(train)), trace = 0)
pred[["Backward (BIC)"]] <- predict(logit_bwd, test, type = "response")

# Lasso, lambda chosen by 10-fold cross-validation (one-standard-error rule)
set.seed(1)
cv_lasso <- cv.glmnet(make_x(train), train$default, nfolds = 10, alpha = 1, family = "binomial")
pred[["Lasso"]] <- as.numeric(predict(cv_lasso, make_x(test), s = "lambda.1se", type = "response"))

knn_class <- run_knn(train, test, best_k)

set.seed(1)
rf <- randomForest(as.factor(default) ~ ., data = train, mtry = 4, ntree = 100, importance = TRUE)
pred[["Random forest"]] <- predict(rf, test, type = "prob")[, 2]

set.seed(1)
boost <- gbm(default ~ ., data = train, distribution = "bernoulli",
             n.trees = 1000, interaction.depth = 4, shrinkage = 0.01)
pred[["Boosting"]] <- predict(boost, test, n.trees = 1000, type = "response")

# ---- 3. Test results ----

results <- do.call(rbind, lapply(names(pred), function(m) {
  data.frame(Model = m, AUC = get_auc(y_ts, pred[[m]]), t(metrics(pred[[m]], y_ts, best_thresh)))
}))
# KNN predicts a class, so it uses a majority vote instead of the threshold
results <- rbind(results, data.frame(Model = paste0("KNN (k = ", best_k, ")"),
                                     AUC = get_auc(y_ts, knn_class),
                                     t(metrics(knn_class, y_ts, 0.5))))
results[-1] <- round(results[-1], 3)
print(results)
write.csv(results, "results/test_results.csv", row.names = FALSE)

# ---- 4. Is loan term leaking information about the outcome? ----

# Default rate for whole-year terms and all other terms
whole_year <- round(sba$term_years * 12) %% 12 == 0
table(whole_year)
term_rates <- tapply(sba$default, whole_year, mean)
term_rates

# The same models without loan term
no_term <- function(d) d[names(d) != "term_years"]
logit_nt <- glm(default ~ ., family = binomial, data = no_term(train))
set.seed(1)
rf_nt <- randomForest(as.factor(default) ~ ., data = no_term(train), mtry = 4, ntree = 100)
set.seed(1)
boost_nt <- gbm(default ~ ., data = no_term(train), distribution = "bernoulli",
                n.trees = 1000, interaction.depth = 4, shrinkage = 0.01)

p_logit_nt <- predict(logit_nt, test, type = "response")
p_rf_nt    <- predict(rf_nt, test, type = "prob")[, 2]
p_boost_nt <- predict(boost_nt, test, n.trees = 1000, type = "response")

leak <- data.frame(Model = c("Logit", "Random forest", "Boosting"),
                   AUC_with_term = c(get_auc(y_ts, pred[["Logit"]]),
                                     get_auc(y_ts, pred[["Random forest"]]),
                                     get_auc(y_ts, pred[["Boosting"]])),
                   AUC_without_term = c(get_auc(y_ts, p_logit_nt),
                                        get_auc(y_ts, p_rf_nt),
                                        get_auc(y_ts, p_boost_nt)))
leak[-1] <- round(leak[-1], 3)
print(leak)
write.csv(leak, "results/loan_term_check.csv", row.names = FALSE)

# ---- 5. Figures ----

blue <- "#2B6CB0"
gray <- "#A0AEC0"

png("figures/auc_with_and_without_term.png", width = 1600, height = 1000, res = 200)
par(mar = c(3, 4.5, 3.5, 1))
bp <- barplot(t(as.matrix(leak[-1])), beside = TRUE, names.arg = leak$Model,
              col = c(gray, blue), border = NA, ylim = c(0, 1.12), las = 1, ylab = "Test AUC",
              main = "Test AUC with and without loan term")
text(bp, t(as.matrix(leak[-1])) + 0.03, sprintf("%.2f", t(as.matrix(leak[-1]))), cex = 0.9)
abline(h = 0.5, lty = 2, col = "gray40")
legend("top", c("With loan term", "Without loan term"), fill = c(gray, blue),
       border = NA, bty = "n", horiz = TRUE, cex = 0.9)
dev.off()

png("figures/default_rate_by_term.png", width = 1600, height = 900, res = 200)
par(mar = c(3, 4.5, 3.5, 1))
rates <- 100 * term_rates[c("TRUE", "FALSE")]
bp <- barplot(rates, names.arg = c("Whole-year terms", "All other terms"), col = c(gray, blue),
              border = NA, ylim = c(0, 50), las = 1, ylab = "Charged off (%)",
              main = "Share of loans charged off, by loan term")
text(bp, rates + 2, sprintf("%.1f%%", rates))
dev.off()

png("figures/variable_importance.png", width = 1600, height = 1100, res = 200)
imp <- summary(boost, plotit = FALSE)
imp <- head(imp, 10)
par(mar = c(4.5, 8.5, 3.5, 2))
barplot(rev(imp$rel.inf), names.arg = rev(imp$var), horiz = TRUE, las = 1, col = blue, border = NA,
        xlab = "Relative influence (%)", main = "Boosting: 10 most important variables")
dev.off()

results
leak
c(threshold = best_thresh, k = best_k)
