from django.http import HttpResponse, JsonResponse
from django.urls import path

urlpatterns = [
    path("health", lambda request: JsonResponse({"status": "UP"})),
    path("", lambda request: HttpResponse("Hello from Django")),
]
