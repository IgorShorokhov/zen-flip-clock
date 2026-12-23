function(zenflip_add_test target_name source_file)
    add_executable(${target_name} ${source_file})
    target_link_libraries(${target_name} PRIVATE
        zenflip_core
        Qt6::Test
    )
    add_test(NAME ${target_name} COMMAND ${target_name})
endfunction()

zenflip_add_test(test_engines test_engines.cpp)
zenflip_add_test(test_ics_planner test_ics_planner.cpp)
zenflip_add_test(test_api_client test_api_client.cpp)
zenflip_add_test(test_plan_sync test_plan_sync.cpp)
zenflip_add_test(test_stages test_stages.cpp)
zenflip_add_test(test_updater test_updater.cpp)
