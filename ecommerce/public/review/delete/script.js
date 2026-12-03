// TODO: Implement the code to delete a review and its associated comments
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;
  renderReviewForm();
});

function renderReviewForm() {
  const reviewId = localStorage.getItem("selectedReviewId");
  const formContainer = document.getElementById("reviewFormContainer");

  formContainer.innerHTML = `
    <h2>Update Review</h2>
    <form id="reviewForm">
      <label for="reviewId">Review ID:</label>
      <input type="text" id="reviewId" name="reviewId" value="${reviewId}" readonly>
      <button type="submit">Delete Review</button>
    </form>
  `;

  document
    .getElementById("reviewForm")
    .addEventListener("submit", deleteReview);
}

async function deleteReview(event) {
  event.preventDefault();

  const reviewId = document.getElementById("reviewId").value;
  const token = localStorage.getItem("token");

  try {
    const res = await fetch(`/api/review/delete/${reviewId}`, {
      method: "DELETE",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
    });

    const data = await res.json();
    if (data.success) {
      alert(data.message, "success");
      window.location.href = "/review/retrieve/all";
    } else {
      showError(data.message || "Failed to delete review.");
    }
  } catch (error) {
    console.error("Error deleting review:", error);
    showError("Failed to delete review. Please try again.");
  }
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}
