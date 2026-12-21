cmake_minimum_required(VERSION 3.14)

add_executable(bitvivid_update_svc WIN32
  "main.cpp"
)

target_compile_features(bitvivid_update_svc PRIVATE cxx_std_20)
target_compile_options(bitvivid_update_svc PRIVATE /W3 /EHsc)
target_compile_definitions(bitvivid_update_svc PRIVATE
  UNICODE
  _UNICODE
  NOMINMAX
  WIN32_LEAN_AND_MEAN
  _CRT_SECURE_NO_WARNINGS
  _SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNING
)
target_link_libraries(bitvivid_update_svc PRIVATE
  runtimeobject
  windowsapp
  ole32
  oleaut32
  advapi32
  shell32
  shlwapi
)
