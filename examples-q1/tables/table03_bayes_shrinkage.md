**Table 3. Bayesian shrinkage (partial pooling, level 1) of top-10% rates**

| Group | n | Raw rate | Posterior median | Weight on raw | 95% HDI lower | 95% HDI upper |
|:---|---:|---:|---:|---:|---:|---:|
| A | 200 | 0.310 | 0.304 | 0.944 | 0.243 | 0.369 |
| B | 200 | 0.115 | 0.124 | 0.944 | 0.077 | 0.171 |
| C | 200 | 0.210 | 0.212 | 0.944 | 0.157 | 0.267 |
| small |   5 | 0.600 | 0.350 | 0.296 | 0.133 | 0.702 |

*Note.* Beta-binomial conjugate posteriors in pure R (declared level 1: no Stan/brms/HMC; seed 42). The small group (n = 5) is shrunk from a raw rate of 0.600 towards the pooled mean, with a wide 95% highest-density interval (HDI) declaring its uncertainty.
