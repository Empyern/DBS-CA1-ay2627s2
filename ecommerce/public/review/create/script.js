// TODO: Implement the necessary code for create review functionality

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
  const productId = localStorage.getItem("selectedProductId");
  const productName = localStorage.getItem("selectedProductName");
  const formContainer = document.getElementById("reviewFormContainer");

  formContainer.innerHTML = `
    <h2>Write a Review for ${productName}</h2>
    <form id="reviewForm">
      <label for="productId">Product ID:</label>
      <input type="text" id="productId" name="productId" value="${productId}" readonly>
      <label for="rating">Rating (1-5):</label>
      <input type="number" id="rating" name="rating" min="1" max="5" step="1" required>
      <label for="review">Review Text:</label>
      <textarea id="review" name="review" required></textarea>
      <button type="submit">Submit Review</button>
    </form>
  `;

  document
    .getElementById("reviewForm")
    .addEventListener("submit", createReview);
}

async function createReview(event) {
  event.preventDefault();

  const productId = document.getElementById("productId").value;
  const rating = document.getElementById("rating").value;
  const review = document.getElementById("review").value.trim();
  const token = localStorage.getItem("token");
  console.log(productId, rating, review, token);

  try {
    const res = await fetch("/api/review/create", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ productId, rating, review }),
    });
    console.log(res);
    const data = await res.json();

    if (data.success) {
      alert(data.message || "Review created successfully.", "success");
      window.location.href = "/review/retrieve/";
    } else {
      alert(data.message || "Failed to create review.", "error");
    }
  } catch (error) {
    console.error("Error creating review:", error);
    alert("Failed to create review. Please try again.", "error");
  }
}
