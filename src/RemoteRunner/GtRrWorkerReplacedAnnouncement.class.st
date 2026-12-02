"
I report a worker process exit observed by the watchdog. {{gtMethod:GtRrWorkerReplacedAnnouncement>>oldProcess}} is the process that exited. {{gtMethod:GtRrWorkerReplacedAnnouncement>>newProcess}} is its replacement, or nil if no replacement was started for that exit. See {{gtMethod:GtRrWorkerManager>>deferReplacementsOf:by:with:}}.
"
Class {
	#name : #GtRrWorkerReplacedAnnouncement,
	#superclass : #GtRrWorkerAnnouncement,
	#instVars : [
		'oldProcess',
		'newProcess'
	],
	#category : #'RemoteRunner-Announcements'
}

{ #category : #printing }
GtRrWorkerReplacedAnnouncement >> initializeFromTimestamp: aTimestamp andData: dataParts [

	super initializeFromTimestamp: aTimestamp andData: dataParts.
	oldProcess := dataParts at: 7.
	newProcess := dataParts at: 8.
]

{ #category : #accessing }
GtRrWorkerReplacedAnnouncement >> newProcess [
	"Answer the replacement process, or nil if the exit had no replacement."

	^ newProcess
]

{ #category : #accessing }
GtRrWorkerReplacedAnnouncement >> newProcess: anObject [

	newProcess := anObject
]

{ #category : #accessing }
GtRrWorkerReplacedAnnouncement >> oldProcess [
	"Answer the worker process that exited."

	^ oldProcess
]

{ #category : #accessing }
GtRrWorkerReplacedAnnouncement >> oldProcess: anObject [

	oldProcess := anObject
]

{ #category : #printing }
GtRrWorkerReplacedAnnouncement >> printOneLineContentsOn: stream [

	super printOneLineContentsOn: stream.
	stream
		<< ' | ';
		<< oldProcess asString;
		<< ' | ';
		<< newProcess asString
]
