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
    return res.status(500).json({ success: false, message: error.message });
  }
};

const getAllReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getAllReviews();
    // console.log(reviews);
    return res.status(200).json({ success: true, reviews });
  } catch (err) {
    return res.status(500).json({ success: false, message: "Server error." });
  }
};

module.exports = { createReview, getAllReviews };
