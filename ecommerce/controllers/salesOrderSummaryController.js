const salesOrderSummaryModel = require("../models/salesOrderSummaryModel");

const getSalesOrderSummary = async (req, res) => {
  try {
    const data = await salesOrderSummaryModel.getSalesOrderSummary(req.query);
    res.json({ success: true, data });
  } catch (err) {
    if (err.message) {
      return res.status(400).json({ success: false, message: err.message });
    }
    console.error(err);
    res.status(500).json({ success: false, message: "Server error." });
  }
};

module.exports = { getSalesOrderSummary };
