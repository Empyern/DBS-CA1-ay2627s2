const reviewModel = require("../models/reviewModel");

const createReview = async (req, res) => {
  try {
    const { productId, rating, review } = req.body;
    const memberId = req.user.id;
    const message = await reviewModel.createReview(
      memberId,
      productId,
      rating,
      review,
    );

    return res.status(201).json({
      success: true,
      message: message,
    });
  } catch (error) {
    console.error("Error creating review:", error);
    res.status(500).json({ success: false, message: error.message });
  }
};

module.exports = { createReview };
