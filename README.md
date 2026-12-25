# Predicting Default on SBA 7(a) Small Business Loans

Can you tell which small business loans will be charged off using what is known at approval? This project compares six classifiers in R on SBA loans approved in FY2010–FY2019.

![R 4.x](https://img.shields.io/badge/R-4.x-276DC3) ![Models 6 compared](https://img.shields.io/badge/Models-6_compared-2B6CB0) ![Loans 20,000](https://img.shields.io/badge/Loans-20%2C000-2B6CB0) ![Data SBA 7(a)](https://img.shields.io/badge/Data-SBA_7%28a%29-555555)

**The main finding is a data leak.** Boosting and random forest both reach a test AUC of 0.96, but most of that comes from one variable, loan term. Without it, boosting falls to 0.70 and random forest to 0.67.

![Test AUC with and without loan term](figures/auc_with_and_without_term.png)

## Why loan term looks like a leak

Loans are usually written for a whole number of years. In this sample, 1.1% of whole-year loans were charged off, compared with 42.7% of loans with any other term.

![Share of loans charged off, by loan term](figures/default_rate_by_term.png)

A likely reason is that the file shows each loan's current term, not its original one. If a struggling loan was restructured, its term already reflects the trouble. The data doesn't include the original term, so this can't be confirmed, but **about 0.70 is the more realistic estimate of how well these models would do at approval.**

## Test results

These results include loan term. The test set has 6,021 loans, and 9.7% were charged off.

| Model | AUC | Accuracy | Recall | Precision | F-score |
|---|---|---|---|---|---|
| Boosting | 0.956 | 0.936 | 0.782 | 0.636 | **0.702** |
| Random forest | 0.956 | 0.921 | 0.827 | 0.561 | 0.669 |
| Logit, backward selection (BIC) | 0.875 | 0.906 | 0.515 | 0.516 | 0.515 |
| Logit, all variables | 0.870 | 0.906 | 0.513 | 0.515 | 0.514 |
| Logit, lasso | 0.874 | 0.907 | 0.487 | 0.519 | 0.503 |
| KNN (k = 1) | 0.570 | 0.866 | 0.204 | 0.256 | 0.227 |

Accuracy says little here, because predicting that no loan defaults would already be 90.3% accurate.

![Boosting: 10 most important variables](figures/variable_importance.png)

## Method

```mermaid
flowchart LR
    A[545,751 loans] --> B[Clean:<br/>317,457 loans]
    B --> C[Sample:<br/>20,000 loans]
    C --> D[Train 70%]
    C --> E[Test 30%]
    D --> F[Tune on a<br/>validation set]
    F --> G[Refit 6 models]
    G --> H[Final results]
    E --> H
    H ~~~ P[" "]:::hidden ~~~ Q[" "]:::hidden
    classDef hidden fill:none,stroke:none,color:transparent
```

1. **Clean:** start with 545,751 loans, then keep those that were paid in full or charged off and whose full term had ended by FY2026. That leaves 317,457 loans.
2. **Sample and split:** draw 20,000 loans, with 70% for training and 30% for testing.
3. **Tune:** hold out 25% of the training set to choose the classification threshold (0.25, from the logit model's best F-score) and the number of neighbors for KNN.
4. **Test:** refit each model on the full training set and measure it once on the test set.

The 17 explanatory variables cover the loan (amount, rate, term, guarantee share), the business (industry, age, type, region) and the lender (type, same state as the business). Charge-off and payoff dates are left out because they reveal the outcome.

## Run it

You need R 4.0 or newer.

1. Download the SBA file into `data/` (see [data/README.md](data/README.md)).
2. Install the packages:
   ```r
   install.packages(c("pROC", "glmnet", "class", "randomForest", "gbm"))
   ```
3. From the main project folder, run:
   ```bash
   Rscript R/01_clean_data.R
   Rscript R/02_models.R
   ```

The scripts write the tables to `results/` and the charts to `figures/`. The models take about two minutes.

## Limitations

- The data has no credit scores or financial statements, which lenders use when they decide.
- Only loans whose full term has ended are included, so recent years contain only shorter loans.
- Lender details describe the current lender, which may not be the original one.

## Credits

Team project for ECON 432 (Applied Machine Learning) at the University of Maryland, Fall 2026.

- **Data:** U.S. Small Business Administration, [7(a) & 504 FOIA data](https://data.sba.gov/dataset/7a-504-foia), as of September 30, 2026
- **Based on:** Li, M., Mickel, A., & Taylor, S. (2018). ["Should This Loan be Approved or Denied?": A Large Dataset with Class Assignment Guidelines](https://doi.org/10.1080/10691898.2018.1434342). *Journal of Statistics Education*, 26(1), 55–66.
