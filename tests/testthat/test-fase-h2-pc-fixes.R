## Regressoes da validacao PC da Fase H (brms/mcp reais no Windows):
## (1) priors padrao do brms incompativeis; (2) mcp sem par_x.

test_that("prior specs only include classes/dpars present in model", {
  specs_fn <- getFromNamespace(".bi_brms_prior_specs", "biblioIntegrator")
  ## modelo hurdle SEM efeito aleatorio: sem classe sd
  gp <- data.frame(
    class = c("b", "Intercept", "b", "Intercept", "shape"),
    dpar = c("", "", "hu", "hu", ""), stringsAsFactors = FALSE)
  specs <- specs_fn(gp)
  expect_false("sd" %in% specs$class)
  expect_setequal(specs$dpar[specs$class == "Intercept"], c("", "hu"))
  expect_setequal(specs$dpar[specs$class == "b"], c("", "hu"))
  ## com efeito aleatorio nos dois dpars: sd presente por dpar
  gp2 <- rbind(gp, data.frame(class = c("sd", "sd"),
                              dpar = c("", "hu"),
                              stringsAsFactors = FALSE))
  specs2 <- specs_fn(gp2)
  expect_setequal(specs2$dpar[specs2$class == "sd"], c("", "hu"))
  expect_true(all(specs2$prior[specs2$class == "sd"] ==
                    "exponential(1)"))
})

test_that("mcp wrapper passes par_x = 'year' by default", {
  src <- paste(deparse(biblio_bayes_changepoint_full), collapse = "\n")
  expect_true(grepl('par_x <- "year"', src, fixed = TRUE))
  src2 <- paste(deparse(biblio_bayes_citations), collapse = "\n")
  expect_true(grepl("get_prior", src2, fixed = TRUE))
})
