// Demo data: 3 territories, 5 skills, 6 technicians, 3 customers and 14 requests.
// Run once, in a scratch or developer org. Every run adds another full set.
List<BusinessHours> weekdays = [SELECT Id FROM BusinessHours WHERE Name = 'FieldFix Weekdays' AND IsActive = TRUE];
Id weekdayId = weekdays.isEmpty() ? null : weekdays[0].Id;

// Central has no business hours, so it uses the org default (24 hours in a new org).
Territory__c north = new Territory__c(Name = 'North', Business_Hours__c = weekdayId);
Territory__c south = new Territory__c(Name = 'South', Business_Hours__c = weekdayId);
Territory__c central = new Territory__c(Name = 'Central');
insert new List<Territory__c>{ north, south, central };

Map<String, Skill__c> skills = new Map<String, Skill__c>{
    'Split AC' => new Skill__c(Name = 'Split AC', Category__c = 'AC Repair'),
    'Central AC' => new Skill__c(Name = 'Central AC', Category__c = 'AC Repair'),
    'Wiring' => new Skill__c(Name = 'Wiring', Category__c = 'Electrical'),
    'Desktop Support' => new Skill__c(Name = 'Desktop Support', Category__c = 'IT Support'),
    'Office Networking' => new Skill__c(Name = 'Office Networking', Category__c = 'Networking')
};
insert skills.values();

Technician__c asha = new Technician__c(Name = 'Asha Rao', Territory__c = north.Id, Max_Open_Jobs__c = 5, User__c = UserInfo.getUserId());
Technician__c ravi = new Technician__c(Name = 'Ravi Sen', Territory__c = north.Id, Max_Open_Jobs__c = 4);
Technician__c meera = new Technician__c(Name = 'Meera Das', Territory__c = south.Id, Max_Open_Jobs__c = 5);
Technician__c john = new Technician__c(Name = 'John Mathew', Territory__c = south.Id, Max_Open_Jobs__c = 3);
Technician__c lena = new Technician__c(Name = 'Lena Paul', Territory__c = central.Id, Max_Open_Jobs__c = 2);
Technician__c omar = new Technician__c(Name = 'Omar Khan', Territory__c = central.Id, Max_Open_Jobs__c = 5);
insert new List<Technician__c>{ asha, ravi, meera, john, lena, omar };

insert new List<Technician_Skill__c>{
    new Technician_Skill__c(Technician__c = asha.Id, Skill__c = skills.get('Split AC').Id, Level__c = 3),
    new Technician_Skill__c(Technician__c = asha.Id, Skill__c = skills.get('Wiring').Id, Level__c = 1),
    new Technician_Skill__c(Technician__c = ravi.Id, Skill__c = skills.get('Split AC').Id, Level__c = 2),
    new Technician_Skill__c(Technician__c = ravi.Id, Skill__c = skills.get('Desktop Support').Id, Level__c = 3),
    new Technician_Skill__c(Technician__c = meera.Id, Skill__c = skills.get('Wiring').Id, Level__c = 3),
    new Technician_Skill__c(Technician__c = meera.Id, Skill__c = skills.get('Office Networking').Id, Level__c = 2),
    new Technician_Skill__c(Technician__c = john.Id, Skill__c = skills.get('Central AC').Id, Level__c = 2),
    new Technician_Skill__c(Technician__c = lena.Id, Skill__c = skills.get('Office Networking').Id, Level__c = 3),
    new Technician_Skill__c(Technician__c = omar.Id, Skill__c = skills.get('Wiring').Id, Level__c = 2),
    new Technician_Skill__c(Technician__c = omar.Id, Skill__c = skills.get('Desktop Support').Id, Level__c = 1)
};

List<Account> accounts = new List<Account>{
    new Account(Name = 'Sunrise Offices'),
    new Account(Name = 'Lakeview Apartments'),
    new Account(Name = 'Bright Dental Clinic')
};
insert accounts;

// territory, category, priority, minutes since the request was opened, description
List<List<Object>> rows = new List<List<Object>>{
    new List<Object>{ north.Id, 'AC Repair', 'High', 10, 'AC not cooling on floor 2' },
    new List<Object>{ north.Id, 'AC Repair', 'Medium', 30, 'Yearly service of 4 units' },
    new List<Object>{ north.Id, 'AC Repair', 'Low', 45, 'Remote control is missing' },
    new List<Object>{ north.Id, 'Electrical', 'High', 20, 'Power trips when the oven is on' },
    new List<Object>{ north.Id, 'IT Support', 'Medium', 60, 'Two laptops do not start' },
    new List<Object>{ north.Id, 'Networking', 'Medium', 15, 'New access point (nobody in North has this skill)' },
    new List<Object>{ south.Id, 'Electrical', 'Medium', 90, 'Replace 12 light fittings' },
    new List<Object>{ south.Id, 'AC Repair', 'High', 25, 'Server room is overheating' },
    new List<Object>{ south.Id, 'Networking', 'Low', 120, 'Label the patch panel' },
    new List<Object>{ central.Id, 'Networking', 'High', 200, 'Office is offline (opens At Risk)' },
    new List<Object>{ central.Id, 'Electrical', 'High', 300, 'Main switch is hot (opens Breached)' },
    new List<Object>{ central.Id, 'Networking', 'Medium', 5, 'VPN drops every hour' },
    new List<Object>{ central.Id, 'Networking', 'Low', 5, 'Extra port (Lena is already full)' },
    new List<Object>{ central.Id, 'IT Support', 'Medium', 5, 'Printer setup' }
};
List<Service_Request__c> requests = new List<Service_Request__c>();
for (Integer i = 0; i < rows.size(); i++) {
    requests.add(
        new Service_Request__c(
            Account__c = accounts[Math.mod(i, accounts.size())].Id,
            Territory__c = (Id) rows[i][0],
            Category__c = (String) rows[i][1],
            Priority__c = (String) rows[i][2],
            Opened_Date__c = System.now().addMinutes(-1 * (Integer) rows[i][3]),
            Description__c = (String) rows[i][4],
            City__c = 'Bhubaneswar'
        )
    );
}
insert requests;
System.debug('Created ' + requests.size() + ' requests');
