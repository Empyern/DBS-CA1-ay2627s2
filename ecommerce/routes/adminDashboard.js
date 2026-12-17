const express = require("express");
const router = express.Router();
const salesOrderSummaryController = require("../controllers/salesOrderSummaryController");
const { verifyToken, verifyAdmin } = require("../middleware/auth");

router.get(
  "/dashboard/salesOrderSummary",
  verifyToken,
  verifyAdmin,
  salesOrderSummaryController.getSalesOrderSummary,
);

module.exports = router;
