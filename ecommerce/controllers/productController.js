const productModel = require("../models/productModel");

const getAllProducts = async (req, res) => {
  try {
    const products = await productModel.getAllProducts();
    res.json({ success: true, products });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ success: false, message: "Server error." });
  }
};

const getProductById = async (req, res) => {
  try {
    const { id } = req.params;
    const data = await productModel.getProductWithReviews(id);

    for (const review of data.reviews) {
      for (const comment of review.comments) {
        comment.canDelete =
          comment.comment !== "[deleted]" && comment.memberId === req.user.id;
        delete comment.memberId;
      }
    }

    res.json({ success: true, ...data });
  } catch (err) {
    console.error(err);
    switch (err.code) {
      case "P0002":
        return res.status(404).json({ success: false, message: err.message });
      case "22023":
        return res.status(400).json({ success: false, message: err.message });
      default:
        return res.status(500).json({ success: false, message: "Server error." });
    }
  }
};

module.exports = { getAllProducts, getProductById };
