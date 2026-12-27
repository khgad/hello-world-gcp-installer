const element = document.getElementById("message");

async function showMessage() {
  try {
    const response = await fetch("/api/message");
    const body = await response.json();
    if (!response.ok) {
      throw new Error(body.error);
    }
    element.textContent = body.message;
  } catch (error) {
    console.error(error);
    element.textContent = "Could not load the message";
    element.classList.add("error");
  }
}

showMessage();
