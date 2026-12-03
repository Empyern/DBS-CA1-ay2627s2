// TODO: Implement the necessary code to retrieve and
// display all reviews for a product, along with their comments.
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;
  loadReviews();
});

async function loadReviews() {
  const token = localStorage.getItem("token");

  try {
    const res = await fetch("/api/review/retrieve/all", {
      headers: { Authorization: `Bearer ${token}` },
    });

    const data = await res.json();
    if (data.success) {
      renderReviews(data.reviews);
    } else {
      showError(data.message);
    }
  } catch (err) {
    showError("Failed to load reviews. Please try again.");
  }
}

function renderReviews(reviews) {
  const reviewContainer = document.getElementById("reviewContainer");
  if (reviews.length === 0) {
    reviewContainer.innerHTML = `
        <div class="no-results">
            <h3>No reviews available.</h3>
            <p> Try reviewing some products first. </p>
        </div>
        `;
    return;
  }
  reviewContainer.innerHTML = reviews
    .map((review) => {
      return `
    <div class="review-card">
        <h4>Review ID: ${review.id}</h4>
        <p>Product Name: ${review.name}</p>
        <p>Rating: ${review.rating}</p>
        <p>Review Text: ${review.reviewText}</p>
        <p>Last Updated: ${formatTimestamp(review.updatedAt)}</p>
        <button onclick="goToUpdateReview(${review.id})">Update Review</button>
        <button>Delete Review</button>
    </div>
    `;
    })
    .join("");
}

function goToUpdateReview(reviewId) {
  localStorage.setItem("selectedReviewId", reviewId);
  window.location.href = `/review/update`;
}

function formatTimestamp(value) {
  const timestamp = new Date(value);
  return Number.isNaN(timestamp.getTime())
    ? String(value)
    : timestamp.toLocaleString();
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}
